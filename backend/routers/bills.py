from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Request
from fastapi.responses import Response
from pydantic import BaseModel
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from bill_service import (
    assert_can_access_parcel_bill,
    build_lr_number,
    build_parcel_snapshots,
    compute_bill_totals,
    get_company_bill_config,
    render_bill_pdf,
    serialize_bill,
    to_decimal,
    validate_parcel_for_billing,
)
from database import get_db
from db_helpers import raise_pg_error, set_pg_actor
from models import CrackersShop, Hub, Office, Parcel, ParcelBill, SystemSetting, User, utcnow
from qr_service import resolve_live_tracking_url
from security import get_current_user, require_roles
from serializers import serialize_parcel

router = APIRouter(prefix="/api/v1", tags=["Parcel Confirmation, Bills & PDF"])

ALLOWED_PAYMENT_STATUSES = {"PAID", "TO PAY", "UNPAID"}


class GenerateBillBody(BaseModel):
    paymentStatus: str | None = None
    freightCharge: float | None = None
    loadingCharge: float | None = None
    unloadingCharge: float | None = None
    pickupCharge: float | None = None
    doorDeliveryCharge: float | None = None
    otherCharge: float | None = None
    additionalCharge: float | None = None
    discountAmount: float | None = None
    items: list[dict[str, Any]] | None = None
    updateCharges: bool = False


class UpdateBillSettingsBody(BaseModel):
    companyName: str | None = None
    gstin: str | None = None
    regOfficeAddress: str | None = None
    contactNumbers: str | None = None
    terms: list[str] | None = None


def _ensure_or_update_bill(
    parcel_id: int,
    me: User,
    db: Session,
    body: GenerateBillBody | None = None,
) -> tuple[ParcelBill, Parcel]:
    raw_parcel = db.query(Parcel).filter(Parcel.id == parcel_id).first()
    parcel = validate_parcel_for_billing(raw_parcel)
    assert_can_access_parcel_bill(me, parcel)

    existing = db.query(ParcelBill).filter(ParcelBill.parcel_id == parcel.id).first()
    if existing and (body is None or not body.updateCharges):
        return existing, parcel

    office = db.query(Office).filter(Office.id == parcel.office_id).first()
    pay_raw = ((body.paymentStatus if body and body.paymentStatus else None) or (existing.payment_status if existing else "PAID")).strip().upper()
    if pay_raw not in ALLOWED_PAYMENT_STATUSES:
        raise HTTPException(status_code=400, detail="Payment status must be PAID, TO PAY, or UNPAID.")

    default_freight = existing.freight_charge if existing else parcel.booked_charge
    default_additional = existing.additional_charge if existing else (parcel.additional_charge or 0)

    freight = to_decimal(body.freightCharge if (body and body.freightCharge is not None) else default_freight, "freight_charge")
    loading = to_decimal(body.loadingCharge if (body and body.loadingCharge is not None) else (existing.loading_charge if existing else 0), "loading_charge")
    unloading = to_decimal(body.unloadingCharge if (body and body.unloadingCharge is not None) else (existing.unloading_charge if existing else 0), "unloading_charge")
    pickup = to_decimal(body.pickupCharge if (body and body.pickupCharge is not None) else (existing.pickup_charge if existing else 0), "pickup_charge")
    door_del = to_decimal(body.doorDeliveryCharge if (body and body.doorDeliveryCharge is not None) else (existing.door_delivery_charge if existing else 0), "door_delivery_charge")
    other = to_decimal(body.otherCharge if (body and body.otherCharge is not None) else (existing.other_charge if existing else 0), "other_charge")
    additional = to_decimal(body.additionalCharge if (body and body.additionalCharge is not None) else default_additional, "additional_charge")
    discount = to_decimal(body.discountAmount if (body and body.discountAmount is not None) else (existing.discount_amount if existing else 0), "discount_amount")

    subtotal, grand_total, words = compute_bill_totals(
        freight_charge=freight,
        loading_charge=loading,
        unloading_charge=unloading,
        pickup_charge=pickup,
        door_delivery_charge=door_del,
        other_charge=other,
        additional_charge=additional,
        discount_amount=discount,
    )

    comp_snap, send_snap, recv_snap, terms_snap, items_list = build_parcel_snapshots(
        parcel,
        db,
        custom_items=body.items if (body and body.items) else (existing.items_json if existing else None),
    )

    set_pg_actor(db, me.id)
    if existing:
        existing.payment_status = pay_raw
        existing.freight_charge = freight
        existing.loading_charge = loading
        existing.unloading_charge = unloading
        existing.pickup_charge = pickup
        existing.door_delivery_charge = door_del
        existing.other_charge = other
        existing.additional_charge = additional
        existing.subtotal = subtotal
        existing.discount_amount = discount
        existing.grand_total = grand_total
        existing.amount_in_words = words
        existing.items_json = items_list
        existing.company_snapshot = comp_snap
        existing.sender_snapshot = send_snap
        existing.receiver_snapshot = recv_snap
        existing.terms_snapshot = terms_snap
        try:
            db.commit()
            db.refresh(existing)
        except SQLAlchemyError as exc:
            db.rollback()
            raise_pg_error(exc)
        return existing, parcel

    bill = ParcelBill(
        parcel_id=parcel.id,
        lr_number=build_lr_number(office, parcel),
        payment_status=pay_raw,
        freight_charge=freight,
        loading_charge=loading,
        unloading_charge=unloading,
        pickup_charge=pickup,
        door_delivery_charge=door_del,
        other_charge=other,
        additional_charge=additional,
        subtotal=subtotal,
        discount_amount=discount,
        grand_total=grand_total,
        amount_in_words=words,
        items_json=items_list,
        company_snapshot=comp_snap,
        sender_snapshot=send_snap,
        receiver_snapshot=recv_snap,
        terms_snapshot=terms_snap,
        generated_by=me.id,
    )
    db.add(bill)
    try:
        db.commit()
        db.refresh(bill)
        return bill, parcel
    except IntegrityError:
        db.rollback()
        winner = db.query(ParcelBill).filter(ParcelBill.parcel_id == parcel.id).first()
        if winner:
            return winner, parcel
        raise HTTPException(status_code=409, detail="Duplicate bill generation conflict. Please retry.")
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)


@router.get("/parcels/{parcel_id}")
def get_parcel_by_id(
    parcel_id: int,
    request: Request,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    parcel = db.query(Parcel).filter(Parcel.id == parcel_id).first()
    if not parcel:
        raise HTTPException(status_code=404, detail="Parcel not found.")
    if me.role == "collector" and parcel.assigned_collector_id != me.id:
        raise HTTPException(status_code=403, detail="Unauthorized: parcel is not assigned to your account.")
    if me.role == "manager":
        same_office = me.office_id is not None and parcel.office_id == me.office_id
        if parcel.booked_by != me.id and not same_office:
            raise HTTPException(status_code=403, detail="Unauthorized: parcel belongs to another branch.")

    user_map = {u.id: u for u in db.query(User).all()}
    shop_map = {s.id: s for s in db.query(CrackersShop).all()}
    hub_map = {h.id: h for h in db.query(Hub).all()}
    live_url = resolve_live_tracking_url(str(parcel.qr_code), None, request)
    return {"parcel": serialize_parcel(parcel, list(parcel.history), user_map, shop_map, hub_map, live_url)}


@router.post("/parcels/{parcel_id}/bill")
def generate_or_fetch_parcel_bill(
    parcel_id: int,
    request: Request,
    body: GenerateBillBody | None = None,
    me: User = Depends(require_roles("admin", "manager")),
    db: Session = Depends(get_db),
):
    bill, parcel = _ensure_or_update_bill(parcel_id, me, db, body)
    tracking_url = resolve_live_tracking_url(str(parcel.qr_code), None, request)
    return {"bill": serialize_bill(bill, parcel, tracking_url)}


@router.get("/parcels/{parcel_id}/bill")
def get_parcel_bill(
    parcel_id: int,
    request: Request,
    me: User = Depends(require_roles("admin", "manager")),
    db: Session = Depends(get_db),
):
    bill, parcel = _ensure_or_update_bill(parcel_id, me, db, None)
    tracking_url = resolve_live_tracking_url(str(parcel.qr_code), None, request)
    return {"bill": serialize_bill(bill, parcel, tracking_url)}


@router.get("/parcels/{parcel_id}/bill/pdf")
def download_parcel_bill_pdf(
    parcel_id: int,
    request: Request,
    me: User = Depends(require_roles("admin", "manager")),
    db: Session = Depends(get_db),
):
    bill, parcel = _ensure_or_update_bill(parcel_id, me, db, None)
    tracking_url = resolve_live_tracking_url(str(parcel.qr_code), None, request)
    bill_data = serialize_bill(bill, parcel, tracking_url)
    try:
        pdf_bytes = render_bill_pdf(bill_data)
    except Exception as exc:
        raise HTTPException(status_code=500, detail="Failed to generate bill PDF document.") from exc

    filename = bill_data["pdf_filename"]
    return Response(
        content=pdf_bytes,
        media_type="application/pdf",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "Cache-Control": "no-store",
        },
    )


@router.get("/bill-settings")
def get_bill_settings(
    _me: User = Depends(require_roles("admin", "manager")),
    db: Session = Depends(get_db),
):
    return get_company_bill_config(db)


@router.put("/bill-settings")
def update_bill_settings(
    body: UpdateBillSettingsBody,
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    updates: dict[str, str] = {}
    if body.companyName is not None and body.companyName.strip():
        updates["company_name"] = body.companyName.strip()[:500]
    if body.gstin is not None and body.gstin.strip():
        updates["company_gstin"] = body.gstin.strip()[:500]
    if body.regOfficeAddress is not None and body.regOfficeAddress.strip():
        updates["company_reg_address"] = body.regOfficeAddress.strip()[:500]
    if body.contactNumbers is not None and body.contactNumbers.strip():
        updates["company_contact"] = body.contactNumbers.strip()[:500]
    if body.terms is not None:
        cleaned_terms = [t.strip()[:500] for t in body.terms if t and t.strip()]
        if not cleaned_terms:
            raise HTTPException(status_code=400, detail="At least one term & condition is required.")
        for idx in range(1, 8):
            if idx <= len(cleaned_terms):
                updates[f"bill_term_{idx}"] = cleaned_terms[idx - 1]

    set_pg_actor(db, admin.id)
    now = utcnow()
    for key, val in updates.items():
        row = db.query(SystemSetting).filter(SystemSetting.setting_key == key).first()
        if row:
            row.setting_value = val
            row.updated_by = admin.id
            row.updated_at = now
        else:
            db.add(SystemSetting(setting_key=key, setting_value=val, updated_by=admin.id, updated_at=now))

    try:
        db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)

    return get_company_bill_config(db)

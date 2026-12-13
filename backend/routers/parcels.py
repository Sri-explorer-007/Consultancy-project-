import html
import json
import re
from typing import Any

from fastapi import APIRouter, Depends, HTTPException, Request, WebSocket, WebSocketDisconnect
from fastapi.responses import HTMLResponse
from pydantic import BaseModel
from sqlalchemy import desc
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from database import SessionLocal, get_db
from db_helpers import (
    map_flutter_stage_to_code,
    normalize_phone,
    parse_dimensions,
    raise_pg_error,
    set_pg_actor,
)
from models import (
    CrackersShop,
    Hub,
    Notification,
    Office,
    Parcel,
    ParcelCategory,
    ParcelStatus,
    PricingConfig,
    ProductType,
    RateSlab,
    Role,
    User,
    utcnow,
)
from qr_service import UUID_RE, extract_qr_lookup, resolve_live_tracking_url, suggest_next_stage
from security import get_current_user, require_roles, resolve_user_from_token
from serializers import serialize_notification, serialize_parcel

router = APIRouter(tags=["Parcels, QR Tracking & Notifications"])


class TrackingConnectionManager:
    def __init__(self) -> None:
        self._clients: list[dict[str, Any]] = []

    async def connect(
        self,
        websocket: WebSocket,
        user: User | None = None,
        track_token: str | None = None,
    ) -> dict[str, Any]:
        await websocket.accept()
        meta = {"ws": websocket, "user": user, "track_token": track_token}
        self._clients.append(meta)
        await websocket.send_text(json.dumps({"type": "connected", "timestamp": utcnow().isoformat()}))
        return meta

    def disconnect(self, meta: dict[str, Any]) -> None:
        if meta in self._clients:
            self._clients.remove(meta)

    async def broadcast(
        self,
        event_type: str,
        payload: dict[str, Any],
        office_id: int | None,
        collector_id: int | None,
        qr_token: str | None,
    ) -> None:
        message = json.dumps(
            {
                "type": event_type,
                "payload": payload,
                "timestamp": utcnow().isoformat(),
            }
        )
        stale: list[dict[str, Any]] = []
        for client in list(self._clients):
            try:
                if client["track_token"]:
                    if qr_token and str(client["track_token"]).lower() == str(qr_token).lower():
                        await client["ws"].send_text(message)
                    continue
                u: User | None = client["user"]
                if not u:
                    continue
                role = u.role
                allowed = (
                    role == "admin"
                    or (role == "manager" and u.office_id is not None and office_id == u.office_id)
                    or (role == "collector" and collector_id == u.id)
                )
                if allowed:
                    await client["ws"].send_text(message)
            except Exception:
                stale.append(client)
        for s in stale:
            self.disconnect(s)


ws_hub = TrackingConnectionManager()


class VerifyQrBody(BaseModel):
    qrPayload: str | None = None
    scannedData: str | None = None


class ScanParcelBody(BaseModel):
    status: str | None = None
    stage: str | None = None
    location: str | None = None
    qrPayload: str | None = None


def _parcel_query_for(me: User, db: Session):
    q = db.query(Parcel)
    if me.role == "manager":
        q = q.filter((Parcel.booked_by == me.id) | (Parcel.office_id == me.office_id))
    elif me.role == "collector":
        q = q.filter(Parcel.assigned_collector_id == me.id)
    return q


def _serialize_parcel_full(p: Parcel, request: Request, db: Session) -> dict[str, Any]:
    user_map = {u.id: u for u in db.query(User).all()}
    shop_map = {s.id: s for s in db.query(CrackersShop).all()}
    hub_map = {h.id: h for h in db.query(Hub).all()}
    live_url = resolve_live_tracking_url(str(p.qr_code), None, request)
    return serialize_parcel(p, list(p.history), user_map, shop_map, hub_map, live_url)


def _find_parcel_by_lookup(raw: str, db: Session) -> Parcel | None:
    parsed = extract_qr_lookup(raw)
    if parsed.qr_token and UUID_RE.match(parsed.qr_token):
        return db.query(Parcel).filter(Parcel.qr_code == parsed.qr_token).first()
    if parsed.parcel_code:
        m = re.match(r"^PRC-(\d+)$", parsed.parcel_code, re.IGNORECASE)
        if m:
            return db.query(Parcel).filter(Parcel.id == int(m.group(1))).first()
    if parsed.tracking_id:
        clean = parsed.tracking_id.lstrip("#").upper()
        return db.query(Parcel).filter(Parcel.tracking_id.ilike(clean)).first()
    return None


@router.get("/api/v1/parcels")
def list_parcels(
    request: Request,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    rows = _parcel_query_for(me, db).order_by(desc(Parcel.booked_at)).all()
    user_map = {u.id: u for u in db.query(User).all()}
    shop_map = {s.id: s for s in db.query(CrackersShop).all()}
    hub_map = {h.id: h for h in db.query(Hub).all()}
    return {
        "parcels": [
            serialize_parcel(
                p,
                list(p.history),
                user_map,
                shop_map,
                hub_map,
                resolve_live_tracking_url(str(p.qr_code), None, request),
            )
            for p in rows
        ]
    }


@router.post("/api/v1/parcels", status_code=201)
async def create_parcel(
    request: Request,
    payload: dict[str, Any],
    me: User = Depends(require_roles("admin", "manager")),
    db: Session = Depends(get_db),
):
    sender_name = str(payload.get("senderName") or "").strip()
    receiver_name = str(payload.get("receiverName") or "").strip()
    if not sender_name or not receiver_name:
        raise HTTPException(status_code=400, detail="Sender name and receiver name are required.")

    office_id = int(payload["branchId"]) if payload.get("branchId") else me.office_id
    if not office_id:
        first_office = db.query(Office).first()
        office_id = first_office.id if first_office else 1

    booked_by_user = me
    if me.role != "manager":
        mgr = (
            db.query(User)
            .join(Role)
            .filter(Role.name == "MANAGER", User.office_id == office_id, User.is_active.is_(True))
            .first()
        )
        if not mgr:
            raise HTTPException(status_code=400, detail="Selected office has no active Manager to book parcels.")
        booked_by_user = mgr

    entry_raw = str(payload.get("entryType") or "").lower()
    entry_type = "SHOP_PICKUP" if ("shop" in entry_raw or "collection" in entry_raw) else "OFFICE_ENTRY"
    shop_id = int(payload["shopId"]) if payload.get("shopId") else None
    if entry_type == "SHOP_PICKUP" and not shop_id:
        raise HTTPException(status_code=400, detail="Crackers shop is required for Shop Collection.")

    dest_raw = str(payload.get("destinationType") or "").lower()
    dest_type = "HOME" if "chennai" in dest_raw and "outside" not in dest_raw else "HUB"
    hub_id = int(payload["hubId"]) if payload.get("hubId") else None
    delivery_address = str(payload.get("destinationAddress") or payload.get("destinationName") or "").strip() or None
    if dest_type == "HUB" and not hub_id:
        first_hub = db.query(Hub).filter(Hub.is_active.is_(True)).first()
        if not first_hub:
            raise HTTPException(status_code=400, detail="No active destination hub found.")
        hub_id = first_hub.id
    if dest_type == "HOME":
        hub_id = None
        delivery_address = delivery_address or "Chennai Door Delivery"

    prod_name = str(payload.get("productType") or "Crackers Box").strip()
    prod_obj = db.query(ProductType).filter(ProductType.name.ilike(prod_name)).first() or db.query(ProductType).first()
    cat_name = str(payload.get("category") or "Medium").strip()
    cat_obj = db.query(ParcelCategory).filter(ParcelCategory.name.ilike(cat_name)).first() or db.query(ParcelCategory).first()
    p_cfg = db.query(PricingConfig).order_by(desc(PricingConfig.effective_from)).first()
    slab = db.query(RateSlab).filter(RateSlab.category_id == cat_obj.id).first() or db.query(RateSlab).first()
    first_status = db.query(ParcelStatus).filter(ParcelStatus.code == "ORDER_PLACED").first()

    l_cm, w_cm, h_cm = parse_dimensions(payload.get("dimensionsCm"))
    if l_cm > 9999 or w_cm > 9999 or h_cm > 9999:
        raise HTTPException(
            status_code=400,
            detail="Dimensions (L × W × H cm) are too large. Maximum allowed is 9999 cm per side.",
        )
    wt = max(0.1, float(payload.get("weightKg") or 1.0))
    if wt > 99999:
        raise HTTPException(
            status_code=400,
            detail="Weight is too large. Maximum allowed is 99999 kg.",
        )

    set_pg_actor(db, booked_by_user.id, scan_location="Office Booking", scanned=False)
    parcel = Parcel(
        tracking_id="PENDING",
        office_id=office_id,
        entry_type=entry_type,
        destination_type=dest_type,
        booked_by=booked_by_user.id,
        crackers_shop_id=shop_id,
        hub_id=hub_id,
        product_type_id=prod_obj.id,
        category_id=cat_obj.id,
        pricing_config_id=p_cfg.id,
        rate_slab_id=slab.id,
        current_status_id=first_status.id,
        sender_name=sender_name,
        sender_phone=normalize_phone(payload.get("senderMobile"), "+919842110001"),
        receiver_name=receiver_name,
        receiver_phone=normalize_phone(payload.get("receiverMobile"), "+919840022110"),
        delivery_address=delivery_address,
        description=str(payload.get("description") or "Standard Parcel").strip(),
        quantity=max(1, int(payload.get("quantity") or 1)),
        length_cm=l_cm,
        width_cm=w_cm,
        height_cm=h_cm,
        weight_kg=round(wt, 3),
        distance_km=50.0,
        chargeable_weight_kg=round(wt, 3),
        booked_charge=0,
        additional_charge=0,
        price_breakdown={},
    )
    db.add(parcel)
    try:
        db.flush()
        db.refresh(parcel)

        collector_id = int(payload["collectorId"]) if payload.get("collectorId") else None
        if collector_id:
            set_pg_actor(db, booked_by_user.id, scan_location="Collector Assigned", scanned=False)
            parcel.assigned_collector_id = collector_id
            db.flush()
            db.refresh(parcel)

        db.commit()
        db.refresh(parcel)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)

    serialized = _serialize_parcel_full(parcel, request, db)
    await ws_hub.broadcast(
        "parcel_created",
        {"parcel": serialized},
        parcel.office_id,
        parcel.assigned_collector_id,
        str(parcel.qr_code),
    )
    return {"parcel": serialized}


@router.post("/api/v1/parcels/verify-qr")
def verify_qr(
    request: Request,
    body: VerifyQrBody,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    raw = (body.qrPayload or body.scannedData or "").strip()
    if not raw:
        raise HTTPException(status_code=400, detail="Please scan a QR code or enter a Tracking ID.")

    parcel = _find_parcel_by_lookup(raw, db)
    if not parcel:
        raise HTTPException(status_code=404, detail=f'Invalid QR / Tracking ID "{raw}" — parcel not found.')

    if me.role == "collector" and parcel.assigned_collector_id != me.id:
        raise HTTPException(status_code=403, detail="Unauthorized scan: parcel is assigned to another collector.")
    if me.role == "manager" and parcel.booked_by != me.id and (me.office_id is None or parcel.office_id != me.office_id):
        raise HTTPException(
            status_code=403,
            detail=f"Unauthorized scan: parcel #{parcel.tracking_id} belongs to another branch.",
        )
    if parcel.status_obj and parcel.status_obj.is_final:
        raise HTTPException(status_code=409, detail="Duplicate scan blocked: parcel is already Delivered.")

    serialized = _serialize_parcel_full(parcel, request, db)
    return {
        "verified": True,
        "detected_url": serialized["tracking_url"],
        "qr_token": str(parcel.qr_code),
        "suggested_next_stage": suggest_next_stage(serialized["status"]),
        "parcel": serialized,
    }


@router.post("/api/v1/parcels/{parcel_id}/scan")
async def scan_parcel(
    parcel_id: int,
    request: Request,
    body: ScanParcelBody,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    raw_status = (body.status or body.stage or "").strip()
    if not raw_status:
        raise HTTPException(status_code=400, detail="Operational stage/status is required.")

    parcel = db.query(Parcel).filter(Parcel.id == parcel_id).first()
    if not parcel:
        raise HTTPException(status_code=404, detail="Parcel not found.")
    if parcel.status_obj and parcel.status_obj.is_final:
        raise HTTPException(status_code=409, detail="Duplicate scan blocked: parcel is already Delivered.")

    target_code = map_flutter_stage_to_code(raw_status, parcel.destination_type)
    target_status = db.query(ParcelStatus).filter(ParcelStatus.code == target_code).first()
    if not target_status:
        raise HTTPException(status_code=400, detail=f"Unknown parcel status: {target_code}")

    loc = (body.location or "").strip() or "Sivakasi Collection Point"
    set_pg_actor(db, me.id, scan_location=loc, scanned=True)
    parcel.current_status_id = target_status.id
    try:
        db.commit()
        db.refresh(parcel)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)

    serialized = _serialize_parcel_full(parcel, request, db)
    await ws_hub.broadcast(
        "parcel_updated",
        {"parcel": serialized},
        parcel.office_id,
        parcel.assigned_collector_id,
        str(parcel.qr_code),
    )
    return {"parcel": serialized}


@router.get("/api/v1/public/track/{token}")
def public_track_json(token: str, request: Request, db: Session = Depends(get_db)):
    parcel = _find_parcel_by_lookup(token, db)
    if not parcel:
        raise HTTPException(status_code=404, detail="Tracking record not found.")
    return {"parcel": _serialize_parcel_full(parcel, request, db)}


@router.get("/track/{token}", response_class=HTMLResponse)
def public_track_page(token: str, request: Request, db: Session = Depends(get_db)):
    parcel = _find_parcel_by_lookup(token, db)
    if not parcel:
        return HTMLResponse("<h1>Parcel Not Found</h1>", status_code=404)
    p = _serialize_parcel_full(parcel, request, db)
    rows = "".join(
        f"<li><strong>{html.escape(e['status'])}</strong> — {html.escape(e['location'])} ({html.escape(e['created_at'])})</li>"
        for e in p["history"]
    )
    return HTMLResponse(
        f"""<!DOCTYPE html>
<html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>{html.escape(p['tracking_id'])} — Peramman Parcel Tracking</title>
<style>body{{font-family:system-ui,sans-serif;max-width:600px;margin:24px auto;padding:0 16px;background:#f8fafc;color:#0f172a}}
.card{{background:#fff;border-radius:16px;padding:20px;box-shadow:0 2px 10px rgba(0,0,0,.06)}}
.badge{{display:inline-block;padding:4px 12px;border-radius:999px;background:#dbeafe;color:#1e40af;font-weight:600}}</style>
</head><body><div class="card">
<h2>Peramman Parcel Service</h2>
<p><strong>Tracking ID:</strong> {html.escape(p['tracking_id'])}</p>
<p><strong>Status:</strong> <span class="badge">{html.escape(p['status'])}</span></p>
<p><strong>From:</strong> {html.escape(p['source_name'])} &rarr; <strong>To:</strong> {html.escape(p['destination_name'])}</p>
<h3>Timeline</h3><ul>{rows}</ul>
</div></body></html>"""
    )


# ==================== NOTIFICATIONS & WEBSOCKET ====================


@router.get("/api/v1/notifications")
def list_notifications(me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = (
        db.query(Notification)
        .filter(Notification.user_id == me.id)
        .order_by(desc(Notification.created_at))
        .all()
    )
    return {"notifications": [serialize_notification(n, me.role) for n in rows]}


@router.delete("/api/v1/notifications")
def clear_notifications(me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    db.query(Notification).filter(Notification.user_id == me.id).delete()
    db.commit()
    return {"cleared": True}


@router.websocket("/ws/tracking")
async def tracking_ws(websocket: WebSocket):
    token = websocket.query_params.get("token")
    track_token = websocket.query_params.get("track")
    db = SessionLocal()
    meta: dict[str, Any] | None = None
    try:
        if token:
            user = resolve_user_from_token(token, db)
            if not user:
                await websocket.close(code=4401)
                return
            meta = await ws_hub.connect(websocket, user=user)
        elif track_token:
            meta = await ws_hub.connect(websocket, track_token=track_token)
        else:
            await websocket.close(code=4401)
            return
        while True:
            await websocket.receive_text()
    except WebSocketDisconnect:
        pass
    finally:
        if meta:
            ws_hub.disconnect(meta)
        db.close()

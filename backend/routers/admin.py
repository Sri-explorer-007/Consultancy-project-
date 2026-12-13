import re
import secrets
from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from sqlalchemy import or_
from sqlalchemy.exc import IntegrityError, SQLAlchemyError
from sqlalchemy.orm import Session

from database import get_db
from db_helpers import normalize_phone, parse_pickup_hours, raise_pg_error, sanitize_email, set_pg_actor
from models import (
    CrackersShop,
    Hub,
    MessageTemplate,
    Office,
    Parcel,
    ParcelCategory,
    ParcelStatus,
    ProductType,
    RateSlab,
    Receiver,
    Role,
    User,
)
from security import get_current_user, hash_password, require_roles
from serializers import serialize_hub, serialize_office, serialize_shop, serialize_user

router = APIRouter(prefix="/api/v1", tags=["Branches, Users, Shops & Config"])


# ==================== BRANCHES / OFFICES ====================


@router.get("/branches")
def list_branches(_me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.query(Office).order_by(Office.id).all()
    return {"branches": [serialize_office(o) for o in rows]}


@router.post("/branches", status_code=201)
def create_branch(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    name = str(payload.get("name") or "").strip()
    code = str(payload.get("code") or "").strip().upper()
    if not name or not code:
        raise HTTPException(status_code=400, detail="Branch name and code are required.")
    set_pg_actor(db, admin.id)
    o = Office(
        name=name,
        code=code,
        address=str(payload.get("address") or "Sivakasi Main Road").strip(),
        phone=str(payload.get("phone") or "+91 98421 10001").strip(),
        email=str(payload.get("email") or f"{code.lower()}@peramman.com").strip(),
        city=str(payload.get("city") or "Sivakasi").strip(),
        pincode=str(payload.get("pincode") or "626123").strip(),
        operating_hours=str(payload.get("operatingHours") or "08:00 AM – 09:00 PM").strip(),
        is_active=False if payload.get("status") == "Inactive" else True,
    )
    db.add(o)
    try:
        db.commit()
        db.refresh(o)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"branch": serialize_office(o)}


@router.patch("/branches/{branch_id}/status")
def update_branch_status(
    branch_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    o = db.query(Office).filter(Office.id == branch_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Branch not found.")
    set_pg_actor(db, admin.id)
    o.is_active = False if payload.get("status") == "Inactive" else True
    try:
        db.commit()
        db.refresh(o)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"branch": serialize_office(o)}


@router.put("/branches/{branch_id}")
def update_branch(
    branch_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    o = db.query(Office).filter(Office.id == branch_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Branch not found.")
    set_pg_actor(db, admin.id)
    if payload.get("name"):
        o.name = str(payload["name"]).strip()
    if payload.get("code"):
        o.code = str(payload["code"]).strip().upper()
    if payload.get("status"):
        o.is_active = False if payload["status"] == "Inactive" else True
    if payload.get("address") is not None:
        o.address = str(payload["address"]).strip()
    if payload.get("phone") is not None:
        o.phone = str(payload["phone"]).strip()
    if payload.get("email") is not None:
        o.email = str(payload["email"]).strip()
    if payload.get("city") is not None:
        o.city = str(payload["city"]).strip()
    if payload.get("pincode") is not None:
        o.pincode = str(payload["pincode"]).strip()
    if payload.get("operatingHours") is not None:
        o.operating_hours = str(payload["operatingHours"]).strip()
    try:
        db.commit()
        db.refresh(o)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"branch": serialize_office(o)}


@router.delete("/branches/{branch_id}")
def delete_branch(
    branch_id: int,
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    o = db.query(Office).filter(Office.id == branch_id).first()
    if not o:
        raise HTTPException(status_code=404, detail="Branch not found.")
    mgr_count = db.query(User).join(Role).filter(User.office_id == branch_id, Role.name == "MANAGER").count()
    col_count = db.query(User).join(Role).filter(User.office_id == branch_id, Role.name == "COLLECTOR").count()
    shop_count = db.query(CrackersShop).filter(CrackersShop.office_id == branch_id).count()
    active_parcels = (
        db.query(Parcel)
        .join(ParcelStatus)
        .filter(Parcel.office_id == branch_id, ParcelStatus.is_final.is_(False))
        .count()
    )
    reasons = []
    if mgr_count:
        reasons.append(f"{mgr_count} Manager{'s' if mgr_count != 1 else ''}")
    if col_count:
        reasons.append(f"{col_count} Collector{'s' if col_count != 1 else ''}")
    if shop_count:
        reasons.append(f"{shop_count} Shop{'s' if shop_count != 1 else ''}")
    if active_parcels:
        reasons.append(f"{active_parcels} active Parcel{'s' if active_parcels != 1 else ''}")
    if reasons:
        raise HTTPException(
            status_code=409,
            detail=f'Cannot delete "{o.name}" because it has associated records: {", ".join(reasons)}.',
        )
    set_pg_actor(db, admin.id)
    try:
        db.delete(o)
        db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"deleted": branch_id}


@router.post("/branches/{branch_id}/assign-shops")
def assign_shops_to_branch(
    branch_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    shop_ids = payload.get("shopIds") or []
    clean_ids = [int(i) for i in shop_ids if str(i).isdigit()]
    mgr = db.query(User).join(Role).filter(Role.name == "MANAGER", User.office_id == branch_id).first()
    if clean_ids:
        if not mgr:
            raise HTTPException(
                status_code=400,
                detail="This branch needs an active Manager before shops can be assigned.",
            )
        set_pg_actor(db, admin.id)
        try:
            db.query(CrackersShop).filter(CrackersShop.id.in_(clean_ids)).update(
                {"office_id": branch_id, "manager_id": mgr.id},
                synchronize_session=False,
            )
            db.commit()
        except SQLAlchemyError as exc:
            db.rollback()
            raise_pg_error(exc)
    return {"assigned": len(clean_ids)}


# ==================== USERS (ADMIN ONLY CREATES MANAGERS & COLLECTORS) ====================


@router.get("/users")
def list_users(me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    role = me.role
    if role == "admin":
        rows = db.query(User).order_by(User.id).all()
    elif role == "manager":
        rows = (
            db.query(User)
            .join(Role)
            .filter(
                or_(
                    User.id == me.id,
                    (Role.name == "COLLECTOR") & ((User.manager_id == me.id) | (User.office_id == me.office_id)),
                )
            )
            .order_by(User.id)
            .all()
        )
    else:
        rows = [me]
    user_map = {u.id: u for u in db.query(User).all()}
    return {"users": [serialize_user(u, user_map) for u in rows]}


@router.post("/users", status_code=201)
def create_user(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    role_name = str(payload.get("role") or "collector").strip().upper()
    role_obj = db.query(Role).filter(Role.name == role_name).first()
    if not role_obj:
        raise HTTPException(status_code=400, detail=f"Invalid role: {role_name}")

    name = str(payload.get("name") or "").strip()
    raw_login = str(payload.get("loginId") or "").strip()
    login_id = re.sub(r"[^A-Za-z0-9_.]", "_", raw_login)
    password = str(payload.get("password") or "")
    if not name or len(login_id) < 3 or len(password) < 4:
        raise HTTPException(
            status_code=400,
            detail="Name, Login ID (min 3 chars), and Password (min 4 chars) are required.",
        )

    office_id = int(payload["branchId"]) if payload.get("branchId") else None
    manager_id = int(payload["parentManagerId"]) if payload.get("parentManagerId") else None
    if role_name == "COLLECTOR" and office_id and not manager_id:
        mgr = db.query(User).join(Role).filter(Role.name == "MANAGER", User.office_id == office_id).first()
        if mgr:
            manager_id = mgr.id

    raw_email = str(payload.get("email") or "").strip()
    if "@" in raw_login and (not raw_email or raw_email.endswith("@peramman.com")):
        raw_email = raw_login

    set_pg_actor(db, admin.id)
    u = User(
        role_id=role_obj.id,
        office_id=office_id,
        manager_id=manager_id,
        login_id=login_id,
        email=sanitize_email(raw_email, login_id),
        phone=normalize_phone(payload.get("phone"), f"+9198{secrets.randbelow(90000000)+10000000}"),
        full_name=name,
        password_hash=hash_password(password),
        access_scope="ALL" if role_name == "ADMIN" else "OFFICE",
        is_active=False if payload.get("status") == "Inactive" else True,
    )
    db.add(u)
    try:
        db.commit()
        db.refresh(u)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    user_map = {usr.id: usr for usr in db.query(User).all()}
    return {"user": serialize_user(u, user_map)}


@router.put("/users/{user_id}")
def update_user(
    user_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    u = db.query(User).filter(User.id == user_id).first()
    if not u:
        raise HTTPException(status_code=404, detail="User not found.")
    set_pg_actor(db, admin.id)
    if payload.get("name"):
        u.full_name = str(payload["name"]).strip()
    if payload.get("loginId"):
        clean_login = re.sub(r"[^A-Za-z0-9_.]", "_", str(payload["loginId"]).strip())
        if len(clean_login) >= 3:
            u.login_id = clean_login
    if payload.get("password"):
        pwd = str(payload["password"])
        if pwd != "••••••••" and pwd.strip():
            if len(pwd) < 4:
                raise HTTPException(status_code=400, detail="Password must be at least 4 characters.")
            u.password_hash = hash_password(pwd)
    if payload.get("phone") is not None:
        u.phone = normalize_phone(payload["phone"], u.phone)
    if "branchId" in payload:
        u.office_id = int(payload["branchId"]) if payload["branchId"] else None
    if "parentManagerId" in payload:
        u.manager_id = int(payload["parentManagerId"]) if payload["parentManagerId"] else None
    if payload.get("status"):
        u.is_active = False if payload["status"] == "Inactive" else True
    try:
        db.commit()
        db.refresh(u)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    user_map = {usr.id: usr for usr in db.query(User).all()}
    return {"user": serialize_user(u, user_map)}


@router.patch("/users/{user_id}/status")
def update_user_status(
    user_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    u = db.query(User).filter(User.id == user_id).first()
    if not u:
        raise HTTPException(status_code=404, detail="User not found.")
    set_pg_actor(db, admin.id)
    u.is_active = False if payload.get("status") == "Inactive" else True
    try:
        db.commit()
        db.refresh(u)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    user_map = {usr.id: usr for usr in db.query(User).all()}
    return {"user": serialize_user(u, user_map)}


@router.delete("/users/{user_id}")
def delete_user(
    user_id: int,
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    u = db.query(User).filter(User.id == user_id).first()
    if not u:
        raise HTTPException(status_code=404, detail="User not found.")
    if u.role == "admin":
        raise HTTPException(status_code=400, detail="Cannot delete Admin user.")
    set_pg_actor(db, admin.id)
    try:
        db.delete(u)
        db.commit()
    except IntegrityError:
        db.rollback()
        set_pg_actor(db, admin.id)
        u.is_active = False
        db.commit()
    return {"deleted": user_id}


# ==================== SHOPS ====================


@router.get("/shops")
def list_shops(me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    q = db.query(CrackersShop)
    if me.role == "manager":
        q = q.filter(CrackersShop.manager_id == me.id)
    elif me.role == "collector" and me.office_id:
        q = q.filter(CrackersShop.office_id == me.office_id)
    rows = q.order_by(CrackersShop.id).all()
    office_map = {o.id: o for o in db.query(Office).all()}
    user_map = {u.id: u for u in db.query(User).all()}
    return {"shops": [serialize_shop(s, office_map, user_map) for s in rows]}


@router.post("/shops", status_code=201)
def create_shop(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    name = str(payload.get("name") or "").strip()
    if not name:
        raise HTTPException(status_code=400, detail="Shop name is required.")
    office_id = int(payload["branchId"]) if payload.get("branchId") else None
    manager_id = int(payload["managerId"]) if payload.get("managerId") else None
    if not office_id and manager_id:
        mgr = db.query(User).filter(User.id == manager_id).first()
        office_id = mgr.office_id if mgr else None
    if not office_id:
        first_office = db.query(Office).first()
        office_id = first_office.id if first_office else 1
    if not manager_id:
        mgr = db.query(User).join(Role).filter(Role.name == "MANAGER", User.office_id == office_id).first()
        manager_id = mgr.id if mgr else None
    if not manager_id:
        raise HTTPException(status_code=400, detail="Selected office has no Manager assigned.")

    office = db.query(Office).filter(Office.id == office_id).first()
    code_prefix = office.code[:3].upper() if office and len(office.code) >= 3 else "SVK"
    raw_code = str(payload.get("shopCode") or "").strip().upper()
    if not re.match(r"^SHP-[A-Z]{3}-[0-9]{2,6}$", raw_code):
        raw_code = f"SHP-{code_prefix}-{10 + secrets.randbelow(9900)}"

    p_from, p_to = parse_pickup_hours(payload.get("pickupHours"))
    set_pg_actor(db, admin.id)
    s = CrackersShop(
        shop_code=raw_code,
        office_id=office_id,
        manager_id=manager_id,
        name=name,
        owner_name=str(payload.get("ownerName") or "").strip() or None,
        phone=normalize_phone(payload.get("phone"), "+919842110000"),
        address=str(payload.get("address") or "Sivakasi").strip(),
        pickup_from=p_from,
        pickup_to=p_to,
        verification_status="VERIFIED",
        is_active=True,
    )
    db.add(s)
    try:
        db.commit()
        db.refresh(s)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    office_map = {o.id: o for o in db.query(Office).all()}
    user_map = {u.id: u for u in db.query(User).all()}
    return {"shop": serialize_shop(s, office_map, user_map)}


@router.put("/shops/{shop_id}")
def update_shop(
    shop_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    s = db.query(CrackersShop).filter(CrackersShop.id == shop_id).first()
    if not s:
        raise HTTPException(status_code=404, detail="Shop not found.")
    set_pg_actor(db, admin.id)
    if payload.get("name"):
        s.name = str(payload["name"]).strip()
    if payload.get("ownerName") is not None:
        s.owner_name = str(payload["ownerName"]).strip() or None
    if payload.get("phone") is not None:
        s.phone = normalize_phone(payload["phone"], s.phone or "+919842110000")
    if payload.get("address") is not None:
        s.address = str(payload["address"]).strip()
    if payload.get("branchId"):
        s.office_id = int(payload["branchId"])
    if payload.get("managerId"):
        s.manager_id = int(payload["managerId"])
    p_from, p_to = parse_pickup_hours(payload.get("pickupHours"))
    if p_from and p_to:
        s.pickup_from = p_from
        s.pickup_to = p_to
    try:
        db.commit()
        db.refresh(s)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    office_map = {o.id: o for o in db.query(Office).all()}
    user_map = {u.id: u for u in db.query(User).all()}
    return {"shop": serialize_shop(s, office_map, user_map)}


@router.delete("/shops/{shop_id}")
def delete_shop(
    shop_id: int,
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    s = db.query(CrackersShop).filter(CrackersShop.id == shop_id).first()
    if not s:
        raise HTTPException(status_code=404, detail="Shop not found.")
    set_pg_actor(db, admin.id)
    try:
        db.delete(s)
        db.commit()
    except IntegrityError:
        db.rollback()
        set_pg_actor(db, admin.id)
        s.is_active = False
        db.commit()
    return {"deleted": shop_id}


# ==================== HUBS & RECEIVERS ====================


@router.get("/hubs")
def list_hubs(_me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    return {"hubs": [serialize_hub(h) for h in db.query(Hub).order_by(Hub.id).all()]}


@router.post("/hubs", status_code=201)
def create_hub(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    name = str(payload.get("name") or "").strip()
    if not name:
        raise HTTPException(status_code=400, detail="Hub name is required.")
    set_pg_actor(db, admin.id)
    h = Hub(
        name=name,
        phone=normalize_phone(payload.get("phone"), "+919842110000"),
        address=str(payload.get("address") or "Main Bus Stand").strip(),
        is_active=True,
    )
    db.add(h)
    try:
        db.commit()
        db.refresh(h)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"hub": serialize_hub(h)}


@router.patch("/hubs/{hub_id}/status")
def update_hub_status(
    hub_id: int,
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    h = db.query(Hub).filter(Hub.id == hub_id).first()
    if not h:
        raise HTTPException(status_code=404, detail="Hub not found.")
    set_pg_actor(db, admin.id)
    h.is_active = False if payload.get("status") == "Inactive" else True
    db.commit()
    return {"hub": serialize_hub(h)}


@router.get("/receivers")
def list_receivers(_me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.query(Receiver).order_by(Receiver.id).all()
    return {
        "receivers": [
            {
                "id": str(r.id),
                "name": r.full_name,
                "phone": r.phone,
                "default_address": r.address or "",
            }
            for r in rows
        ]
    }


# ==================== PRICING & MESSAGE TEMPLATES ====================


@router.get("/pricing")
def get_pricing(_me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    products = [
        p.name for p in db.query(ProductType).filter(ProductType.is_active.is_(True)).order_by(ProductType.id).all()
    ]
    slabs = db.query(RateSlab).all()
    cats = {c.id: c for c in db.query(ParcelCategory).all()}
    small_rate, med_rate, large_rate = 45, 55, 70
    min_charge = 150
    for s in slabs:
        cat = cats.get(s.category_id)
        min_charge = max(min_charge, int(float(s.minimum_charge)))
        if cat:
            if cat.name.lower() == "small":
                small_rate = int(float(s.per_kg)) or small_rate
            elif cat.name.lower() == "medium":
                med_rate = int(float(s.per_kg)) or med_rate
            elif cat.name.lower() == "large":
                large_rate = int(float(s.per_kg)) or large_rate
    return {
        "pricing": {
            "product_types": ", ".join(products) if products else "Crackers Box, Sparklers Carton, Gift Box",
            "small_rate": small_rate,
            "medium_rate": med_rate,
            "large_rate": large_rate,
            "collection_charge": 30,
            "max_weight_kg": 50,
            "min_charge": min_charge,
            "max_dimensions_cm": "120 × 90 × 90",
        }
    }


@router.put("/pricing")
def update_pricing(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    set_pg_actor(db, admin.id)
    pt_raw = payload.get("productTypes") or payload.get("product_types")
    pt_list = (
        [x.strip() for x in pt_raw.split(",") if x.strip()]
        if isinstance(pt_raw, str)
        else (pt_raw if isinstance(pt_raw, list) else [])
    )
    for raw_pt in pt_list:
        pt_name = str(raw_pt).strip()
        if pt_name and not db.query(ProductType).filter(ProductType.name == pt_name).first():
            db.add(ProductType(name=pt_name, is_active=True))

    cats = {c.name.lower(): c for c in db.query(ParcelCategory).all()}
    for s in db.query(RateSlab).all():
        if payload.get("minCharge") is not None:
            s.minimum_charge = max(0, int(payload["minCharge"]))
        for cname, key in (("small", "smallRate"), ("medium", "mediumRate"), ("large", "largeRate")):
            c = cats.get(cname)
            if c and s.category_id == c.id and payload.get(key) is not None:
                s.per_kg = max(0, int(payload[key]))
    try:
        db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return get_pricing(admin, db)


@router.get("/messages")
def list_messages(_me: User = Depends(get_current_user), db: Session = Depends(get_db)):
    rows = db.query(MessageTemplate).order_by(MessageTemplate.id).all()
    return {
        "templates": [
            {
                "id": str(t.id),
                "manager_label": t.name,
                "sms_whatsapp_enabled": t.is_active,
                "trigger_events": ["Order Placed", "Dispatched"],
                "template_body": t.body,
            }
            for t in rows
        ]
    }


@router.put("/messages")
def update_message(
    payload: dict[str, Any],
    admin: User = Depends(require_roles("admin")),
    db: Session = Depends(get_db),
):
    tid = int(payload.get("id") or 1)
    t = db.query(MessageTemplate).filter(MessageTemplate.id == tid).first()
    if not t:
        raise HTTPException(status_code=404, detail="Template not found.")
    set_pg_actor(db, admin.id)
    if "smsWhatsappEnabled" in payload:
        t.is_active = bool(payload["smsWhatsappEnabled"])
    if isinstance(payload.get("templateBody"), str) and payload["templateBody"].strip():
        t.body = payload["templateBody"].strip()
    try:
        db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"ok": True}

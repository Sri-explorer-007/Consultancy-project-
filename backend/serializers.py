from typing import Any

from db_helpers import fmt_ts, format_tracking_id, map_status_label_to_flutter
from models import (
    CrackersShop,
    Hub,
    Notification,
    Office,
    Parcel,
    ParcelStatusHistory,
    User,
)


def serialize_office(o: Office) -> dict[str, Any]:
    return {
        "id": str(o.id),
        "name": o.name,
        "code": o.code,
        "status": "Active" if o.is_active else "Inactive",
        "phone": o.phone or "+91 98421 10001",
        "email": o.email or f"{o.code.lower()}@peramman.com",
        "address": o.address or "Sivakasi Main Road",
        "city": o.city or "Sivakasi",
        "pincode": o.pincode or "626123",
        "operating_hours": o.operating_hours or "08:00 AM – 09:00 PM",
    }


def serialize_user(u: User, user_map: dict[int, User] | None = None) -> dict[str, Any]:
    role = u.role
    office = u.office
    parent_mgr = user_map.get(u.manager_id) if (user_map and u.manager_id) else None
    return {
        "id": str(u.id),
        "uid": f"u_{u.id}",
        "name": u.full_name,
        "role": role,
        "login_id": u.login_id,
        "email": u.email or f"{u.login_id.lower()}@peramman.com",
        "phone": u.phone,
        "branch_id": str(u.office_id) if u.office_id else None,
        "branch_name": office.name if office else ("Head Office" if role == "admin" else None),
        "branch_code": office.code if office else None,
        "parent_manager_id": str(u.manager_id) if u.manager_id else None,
        "parent_manager_name": parent_mgr.full_name if parent_mgr else None,
        "assigned_shop_name": None,
        "status": "Active" if u.is_active else "Inactive",
        "last_login_at": fmt_ts(u.updated_at),
        "assigned_hq": "Sivakasi Main Hub" if role == "admin" else (office.name if office else None),
    }


def serialize_shop(
    s: CrackersShop,
    office_map: dict[int, Office],
    user_map: dict[int, User],
) -> dict[str, Any]:
    office = office_map.get(s.office_id)
    mgr = user_map.get(s.manager_id)
    hours = "09:00 AM – 08:00 PM"
    if s.pickup_from and s.pickup_to:
        hours = f"{s.pickup_from.strftime('%I:%M %p')} – {s.pickup_to.strftime('%I:%M %p')}"
    return {
        "id": str(s.id),
        "shop_code": s.shop_code,
        "name": s.name,
        "owner_name": s.owner_name or "",
        "phone": s.phone or "",
        "address": s.address or "",
        "area": "Sivakasi",
        "pickup_hours": hours,
        "branch_id": str(s.office_id),
        "branch_name": office.name if office else "",
        "manager_id": str(s.manager_id),
        "manager_name": mgr.full_name if mgr else "",
        "verified": s.verification_status == "VERIFIED",
        "status": "Active" if s.is_active else "Inactive",
    }


def serialize_hub(h: Hub) -> dict[str, Any]:
    return {
        "id": str(h.id),
        "name": h.name,
        "location": h.name.split()[0] if h.name else "Hub",
        "phone": h.phone or "",
        "address": h.address or "",
        "status": "Active" if h.is_active else "Inactive",
    }


def serialize_parcel(
    p: Parcel,
    events: list[ParcelStatusHistory],
    user_map: dict[int, User],
    shop_map: dict[int, CrackersShop],
    hub_map: dict[int, Hub],
    tracking_url: str,
) -> dict[str, Any]:
    mgr = user_map.get(p.booked_by)
    col = user_map.get(p.assigned_collector_id) if p.assigned_collector_id else None
    shop = shop_map.get(p.crackers_shop_id) if p.crackers_shop_id else None
    hub = hub_map.get(p.hub_id) if p.hub_id else None
    qr_str = str(p.qr_code)
    status_code = p.status_obj.code if p.status_obj else "ORDER_PLACED"
    status_label = map_status_label_to_flutter(status_code, p.status_obj.label if p.status_obj else "")
    cat_name = p.category_obj.name if p.category_obj else "Medium"
    prod_name = p.product_type_obj.name if p.product_type_obj else "Crackers Box"
    dest_name = hub.name if hub else (p.delivery_address or "Chennai Door Delivery")
    source_name = shop.name if shop else p.sender_name

    history_rows = []
    for ev in sorted(events, key=lambda x: x.changed_at):
        ev_code = ev.status_obj.code if ev.status_obj else ""
        actor = user_map.get(ev.changed_by)
        history_rows.append(
            {
                "status": map_status_label_to_flutter(
                    ev_code, ev.status_obj.label if ev.status_obj else ""
                ).upper(),
                "created_at": fmt_ts(ev.changed_at),
                "location": ev.location_text or source_name,
                "actor_name": actor.full_name if actor else "System",
                "qr_scanned": ev.scanned_by_qr,
            }
        )

    bd = p.price_breakdown if isinstance(p.price_breakdown, dict) else {}
    return {
        "id": str(p.id),
        "parcel_code": f"PRC-{p.id:04d}",
        "tracking_id": format_tracking_id(p.tracking_id),
        "qr_token": qr_str,
        "qr_payload": tracking_url,
        "tracking_url": tracking_url,
        "entry_type": "Shop Collection" if p.entry_type == "SHOP_PICKUP" else "Office Entry",
        "branch_id": str(p.office_id),
        "shop_id": str(p.crackers_shop_id) if p.crackers_shop_id else None,
        "source_name": source_name,
        "sender_name": p.sender_name,
        "sender_mobile": p.sender_phone,
        "sender_address": shop.address if shop and shop.address else "",
        "receiver_name": p.receiver_name,
        "receiver_mobile": p.receiver_phone,
        "destination_type": "Within Chennai" if p.destination_type == "HOME" else "Outside Chennai (Select Hub)",
        "destination_name": dest_name,
        "destination_address": p.delivery_address or (hub.address if hub and hub.address else ""),
        "product_type": prod_name,
        "description": p.description or "Standard Parcel",
        "quantity": int(p.quantity),
        "weight_kg": float(p.weight_kg),
        "dimensions_cm": f"{int(float(p.length_cm))} x {int(float(p.width_cm))} x {int(float(p.height_cm))} cm",
        "category": cat_name,
        "base_charge": float(bd.get("base", p.booked_charge)),
        "additional_charge": float(p.additional_charge or 0),
        "total_charge": float(p.booked_charge) + float(p.additional_charge or 0),
        "status": status_label,
        "manager_id": str(p.booked_by),
        "manager_name": mgr.full_name if mgr else "Manager",
        "collector_id": str(p.assigned_collector_id) if p.assigned_collector_id else None,
        "collector_name": col.full_name if col else None,
        "collector_phone": col.phone if col else None,
        "created_at": fmt_ts(p.booked_at),
        "updated_at": fmt_ts(p.updated_at),
        "history": history_rows,
    }


def serialize_notification(n: Notification, role: str) -> dict[str, Any]:
    return {
        "id": str(n.id),
        "target_role": role,
        "title": n.title,
        "subtitle": n.body or "",
        "created_at": n.created_at.strftime("%I:%M %p") if n.created_at else "",
        "category": "info",
        "read": n.is_read,
        "parcel_tracking_id": None,
    }

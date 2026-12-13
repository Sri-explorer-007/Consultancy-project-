import re
from datetime import datetime, time
from fastapi import HTTPException
from sqlalchemy import text
from sqlalchemy.orm import Session


def set_pg_actor(
    db: Session,
    user_id: int | None,
    scan_location: str | None = None,
    scanned: bool = False,
) -> None:
    """Sets PostgreSQL session settings used by v3 schema triggers and audit logs."""
    if user_id is not None:
        db.execute(text("SELECT set_config('app.user_id', :uid, true)"), {"uid": str(user_id)})
    if scan_location is not None:
        db.execute(text("SELECT set_config('app.scan_location', :loc, true)"), {"loc": scan_location})
    if scanned:
        db.execute(text("SELECT set_config('app.scanned', 'true', true)"))


def raise_pg_error(exc: Exception) -> None:
    """Translates PostgreSQL constraint and trigger exceptions into clean HTTP errors."""
    msg = str(getattr(exc, "orig", exc)).split("\n")[0].strip()
    if "CONTEXT:" in msg:
        msg = msg.split("CONTEXT:")[0].strip()
    for prefix in (
        "psycopg2.errors.RaiseException:",
        "psycopg2.errors.CheckViolation:",
        "psycopg2.errors.UniqueViolation:",
    ):
        if prefix in msg:
            msg = msg.split(prefix, 1)[1].strip()
    print("PG_ERROR:", msg, flush=True)
    lower = msg.lower()
    if "users_login_id_key" in lower:
        raise HTTPException(status_code=409, detail="Login ID already exists. Please use a unique Login ID.")
    if "users_phone_key" in lower:
        raise HTTPException(status_code=409, detail="Phone number already exists. Please use a unique mobile number.")
    if "users_email_key" in lower:
        raise HTTPException(status_code=409, detail="Email already exists. Please use a unique email.")
    if "offices_code_key" in lower:
        raise HTTPException(status_code=409, detail="Branch code already exists.")
    if "crackers_shops_shop_code_key" in lower:
        raise HTTPException(status_code=409, detail="Shop code already exists.")
    if "crackers_shops_office_id_name_key" in lower:
        raise HTTPException(status_code=409, detail="A shop with this name already exists in the selected branch.")
    if "hubs_name_key" in lower:
        raise HTTPException(status_code=409, detail="Hub name already exists.")
    if "numeric field overflow" in lower:
        raise HTTPException(
            status_code=400,
            detail="One of the numeric values (dimensions or weight) exceeds the allowed range.",
        )
    raise HTTPException(status_code=400, detail=msg or "Database validation failed.")


def normalize_phone(raw: str | None, fallback: str = "+919842110000") -> str:
    digits = re.sub(r"\D", "", raw or "")
    if len(digits) == 10 and digits[0] in "6789":
        return f"+91{digits}"
    if len(digits) == 12 and digits.startswith("91") and digits[2] in "6789":
        return f"+{digits}"
    if raw and re.match(r"^\+91[6-9][0-9]{9}$", raw.strip()):
        return raw.strip()
    return fallback


def sanitize_email(raw: str | None, login_id: str) -> str:
    cleaned = str(raw or "").strip().replace(" ", "")
    if re.match(r"^[^@\s]+@[^@\s]+\.[^@\s]+$", cleaned):
        return cleaned
    return f"{login_id.lower()}@peramman.com"


def fmt_ts(dt: datetime | None) -> str:
    if not dt:
        return ""
    return dt.strftime("%d %b %Y • %I:%M %p")


def parse_dimensions(dim_str: str | None) -> tuple[float, float, float]:
    if isinstance(dim_str, str):
        nums = [float(x) for x in re.findall(r"\d+(?:\.\d+)?", dim_str)]
        if len(nums) >= 3:
            return max(1.0, nums[0]), max(1.0, nums[1]), max(1.0, nums[2])
    return 20.0, 20.0, 15.0


def parse_pickup_hours(hours_str: str | None) -> tuple[time | None, time | None]:
    if not isinstance(hours_str, str) or not hours_str.strip():
        return None, None
    matches = re.findall(r"(\d{1,2}:\d{2}\s*(?:AM|PM))", hours_str, re.IGNORECASE)
    if len(matches) >= 2:
        try:
            t1 = datetime.strptime(matches[0].strip().upper(), "%I:%M %p").time()
            t2 = datetime.strptime(matches[1].strip().upper(), "%I:%M %p").time()
            if t2 > t1:
                return t1, t2
        except ValueError:
            pass
    return None, None


def format_tracking_id(raw_tid: str) -> str:
    t = (raw_tid or "").strip()
    return t if t.startswith("#") else f"#{t}"


def map_status_label_to_flutter(code: str, label: str) -> str:
    c = (code or "").upper()
    mapping = {
        "ORDER_PLACED": "Order Placed",
        "ASSIGNED": "Assigned",
        "PACKED": "Packed",
        "COLLECTED": "Collected",
        "DISPATCHED": "Dispatched",
        "IN_TRANSIT": "In Transit",
        "REACHED_HUB": "Reached Destination",
        "DELIVERED_HUB": "Delivered",
        "OUT_FOR_DELIVERY": "In Transit",
        "DELIVERED": "Delivered",
    }
    return mapping.get(c, label or c)


def map_flutter_stage_to_code(raw_status: str, destination_type: str) -> str:
    lower = (raw_status or "").strip().lower()
    if "deliver" in lower or "complete" in lower:
        return "DELIVERED_HUB" if destination_type == "HUB" else "DELIVERED"
    if "out for delivery" in lower:
        return "OUT_FOR_DELIVERY"
    if "reached" in lower or "hub" in lower:
        return "REACHED_HUB"
    if "transit" in lower:
        return "IN_TRANSIT"
    if "dispatch" in lower:
        return "DISPATCHED"
    if "collect" in lower or "confirm" in lower:
        return "COLLECTED"
    if "pack" in lower:
        return "PACKED"
    if "assign" in lower:
        return "ASSIGNED"
    return "COLLECTED"

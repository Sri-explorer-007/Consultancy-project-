import os
import re
import secrets
from dataclasses import dataclass
from urllib.parse import parse_qs, urlparse

from fastapi import Request

QR_TOKEN_RE = re.compile(r"^[A-Za-z0-9_-]{8,64}$")
UUID_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.IGNORECASE)
TRACK_PATH_RE = re.compile(r"/track/([A-Za-z0-9_-]{8,64})/?$")
PARCEL_CODE_RE = re.compile(r"^PRC-(\d+)$", re.IGNORECASE)


@dataclass
class QrLookupResult:
    qr_token: str | None = None
    tracking_id: str | None = None
    parcel_code: str | None = None
    detected_url: str | None = None


def generate_qr_token() -> str:
    return f"pps_{secrets.token_urlsafe(12)}"


def get_request_origin(req: Request) -> str:
    env_url = os.getenv("APP_BASE_URL", "").strip().rstrip("/")
    if env_url and re.match(r"^https?://", env_url, re.IGNORECASE) and "localhost" not in env_url:
        return env_url
    forwarded_proto = (req.headers.get("x-forwarded-proto") or "").split(",")[0].strip()
    proto = forwarded_proto if forwarded_proto in ("http", "https") else req.url.scheme
    forwarded_host = (req.headers.get("x-forwarded-host") or "").split(",")[0].strip()
    host = forwarded_host or req.headers.get("host") or f"localhost:{os.getenv('PORT', '8080')}"
    return f"{proto}://{host}".rstrip("/")


def build_tracking_url(qr_token: str, origin: str) -> str:
    return f"{origin.rstrip('/')}/track/{qr_token}"


def resolve_live_tracking_url(qr_token: str | None, stored_url: str | None, req: Request) -> str:
    origin = get_request_origin(req)
    if qr_token and QR_TOKEN_RE.match(qr_token):
        if stored_url and stored_url.startswith(origin):
            return stored_url
        return build_tracking_url(qr_token, origin)
    return stored_url or ""


def extract_qr_lookup(scanned_data: str) -> QrLookupResult:
    raw = (scanned_data or "").strip()
    if not raw:
        return QrLookupResult()

    # 1. Full unique tracking URL: https://<host>/track/<qr_token>
    if re.match(r"^https?://", raw, re.IGNORECASE):
        try:
            parsed = urlparse(raw)
            match = TRACK_PATH_RE.search(parsed.path or "")
            if match:
                token = match.group(1)
                return QrLookupResult(
                    qr_token=token,
                    detected_url=f"{parsed.scheme}://{parsed.netloc}/track/{token}",
                )
            qs = parse_qs(parsed.query)
            qp = (qs.get("token") or qs.get("qr") or [None])[0]
            if qp and QR_TOKEN_RE.match(qp):
                return QrLookupResult(
                    qr_token=qp,
                    detected_url=f"{parsed.scheme}://{parsed.netloc}/track/{qp}",
                )
        except Exception:
            pass

    # 2. Relative path: /track/<qr_token>
    rel = re.match(r"^/?track/([A-Za-z0-9_-]{8,64})/?$", raw)
    if rel:
        token = rel.group(1)
        return QrLookupResult(qr_token=token, detected_url=f"/track/{token}")

    # 3. Direct cryptographic token or UUID: pps_... or 2a4e5e23-...
    if (raw.startswith("pps_") and QR_TOKEN_RE.match(raw)) or UUID_RE.match(raw):
        return QrLookupResult(qr_token=raw, detected_url=f"/track/{raw}")

    # 4. Flutter legacy pipe format: PPS|#SVK_SPT_000105|PRC-8841|...
    if raw.upper().startswith("PPS|"):
        parts = [p.strip() for p in raw.split("|") if p.strip()]
        second = parts[1] if len(parts) > 1 else ""
        third = parts[2] if len(parts) > 2 else ""
        if second.startswith("http://") or second.startswith("https://") or second.startswith("/track/") or UUID_RE.match(second):
            return extract_qr_lookup(second)
        normalized_tid = second.lstrip("#").upper() if second else None
        code = third.upper() if PARCEL_CODE_RE.match(third) else None
        return QrLookupResult(tracking_id=normalized_tid, parcel_code=code)

    # 5. Direct Parcel Code (PRC-XXXX) or Tracking ID (#SVK_SPT_000105 / SVK_SPT_000105)
    parts = [p.strip() for p in raw.split("|") if p.strip()]
    first = parts[0] if parts else raw
    if PARCEL_CODE_RE.match(first):
        return QrLookupResult(parcel_code=first.upper())
    normalized_tid = first.lstrip("#").upper()
    code = parts[1].upper() if len(parts) > 1 and PARCEL_CODE_RE.match(parts[1]) else None
    return QrLookupResult(tracking_id=normalized_tid, parcel_code=code)


def normalize_scan_stage(raw_status: str) -> tuple[str, str]:
    s = (raw_status or "").strip()
    lower = s.lower()
    if "deliver" in lower or "complete" in lower:
        return ("Delivered", "Delivered")
    if "collect" in lower or "confirm" in lower:
        return ("Collected", "Collected")
    if "pack" in lower:
        return ("Packed", "Packed")
    if "dispatch" in lower:
        return ("Dispatched", "Dispatched")
    if "out for delivery" in lower:
        return ("In Transit", "Out for Delivery")
    if "reached" in lower or "hub" in lower:
        return ("Reached Destination", "Reached Destination Hub")
    if "transit" in lower:
        return ("In Transit", "In Transit")
    if "assign" in lower:
        return ("Assigned", "Assigned")
    return (s or "Collected", s or "Collected")


def suggest_next_stage(current_status: str) -> str:
    s = (current_status or "").lower()
    if s in ("order placed", "pending", "assigned"):
        return "Collected / Confirmed"
    if s == "collected":
        return "Packed"
    if s == "packed":
        return "Dispatched"
    if s == "dispatched":
        return "In Transit"
    return "Delivered / Completed"

# Peramman Parcel Service — FastAPI + PostgreSQL v3 Backend

Modular **FastAPI** backend mapped directly to the **PostgreSQL 16 v3 schema** (`database/01_schema.sql`) and the Flutter mobile client (`lib/data/models/models.dart`).

## Module Layout
- `main.py` — FastAPI app, CORS allowlist, `/api/v1/health`, router wiring, Swagger `/docs`.
- `database.py` — SQLAlchemy engine (`postgresql+psycopg2://`) & `SessionLocal`.
- `models.py` — ORM models for `roles`, `offices`, `hubs`, `users`, `crackers_shops`, `parcel_categories`, `product_types`, `pricing_configs`, `rate_slabs`, `parcel_statuses`, `parcels`, `parcel_status_history`, `message_templates`, `notifications`, `password_reset_otps`.
- `serializers.py` — `snake_case` serializers matching Flutter `models.dart`.
- `db_helpers.py` — Sets `app.user_id`, `app.scan_location`, `app.scanned` per transaction for PostgreSQL triggers, plus constraint error translation.
- `qr_service.py` — UUID / `/track/<uuid>` / Tracking ID / `PRC-XXXX` QR lookup.
- `security.py` — `bcrypt` password verification/hashing & HMAC-SHA256 Bearer tokens.
- `routers/auth.py` — `/api/v1/auth/login`, `/api/v1/profile`, password change & OTP reset.
- `routers/admin.py` — `/api/v1/branches`, `/api/v1/users`, `/api/v1/shops`, `/api/v1/hubs`, `/api/v1/receivers`, `/api/v1/pricing`, `/api/v1/messages`.
- `routers/parcels.py` — `/api/v1/parcels`, `/api/v1/parcels/verify-qr`, `/api/v1/parcels/{id}/scan`, `/track/{token}`, `/ws/tracking`, `/api/v1/notifications`.

## Run Locally
```bash
cd backend
python -m venv .venv
.venv\Scripts\activate   # or: source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Edit .env with your PostgreSQL DATABASE_URL and SESSION_SECRET
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```

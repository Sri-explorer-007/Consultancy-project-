# Peramman Parcel Service Backend

FastAPI backend connected to PostgreSQL 16 via SQLAlchemy.

## Modules
- `main.py`: FastAPI app initialization, CORS setup, `/api/v1/health`, router registration.
- `database.py`: SQLAlchemy engine (`postgresql+psycopg2://`) and `get_db` dependency.
- `models.py`: ORM models for all PostgreSQL tables.
- `serializers.py`: `snake_case` JSON serializers for mobile and web clients.
- `db_helpers.py`: Per-transaction PostgreSQL session variables (`app.user_id`, `app.scan_location`) and error mapping.
- `qr_service.py`: QR token generation and `/track/<token>` payload parsing.
- `security.py`: `bcrypt` password hashing and HMAC-SHA256 Bearer token auth.
- `routers/auth.py`: Login, profile, password change, and OTP password reset.
- `routers/admin.py`: Branches, users, hubs, shops, pricing configs, rate slabs, and message templates.
- `routers/parcels.py`: Parcel booking, QR verification, collector scan updates, tracking, and notifications.

## Local Setup
```bash
cd backend
python -m venv .venv
.venv\Scripts\activate   # or: source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```

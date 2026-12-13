# Peramman Parcel Service — Mobile App & Shared Backend

Role-based parcel logistics platform (**Admin**, **Manager**, **Collector**) built with **Flutter** (mobile frontend), **Python FastAPI** (shared REST + WebSocket API), and **PostgreSQL 16** (centralized database with trigger-enforced business rules).

---

## Project Structure

```text
PERAMMAN_PARCEL_APP/
├── lib/                        # Flutter Mobile Application
│   ├── core/                   # Theme tokens, colors, typography, routes
│   ├── data/
│   │   ├── models/             # Domain models (snake_case JSON contract)
│   │   ├── repositories/       # Typed REST repository (ParcelRepository)
│   │   ├── services/           # ApiClient (--dart-define=API_BASE_URL=...)
│   │   └── seed/               # Offline fallback dataset
│   ├── screens/                # Role-based UI (admin/, manager/, collector/, shared/)
│   ├── state/                  # AppState (Provider + session persistence)
│   └── widgets/                # Shared UI components & QR camera viewfinder
├── backend/                    # Python FastAPI Shared Backend
│   ├── main.py                 # App entrypoint, CORS, /api/v1/health, Swagger /docs
│   ├── database.py             # SQLAlchemy engine & PostgreSQL session setup
│   ├── models.py               # SQLAlchemy ORM mapped to PostgreSQL v3 schema
│   ├── serializers.py          # snake_case JSON serializers matching Flutter models
│   ├── db_helpers.py           # PostgreSQL app.user_id context, error & phone helpers
│   ├── qr_service.py           # UUID / tracking URL QR verification & stage lookup
│   ├── security.py             # bcrypt/PBKDF2 password hashing & Bearer token auth
│   ├── routers/                # Modular endpoints (auth.py, admin.py, parcels.py)
│   ├── .env.example            # Environment variable template
│   └── requirements.txt        # Python dependencies
├── database/                   # PostgreSQL 16 v3 SQL Schema & Setup Scripts
│   ├── 01_schema.sql           # Tables, triggers, tracking counters, charge calc
│   ├── 02_first_admin.sql      # Initial Admin seed
│   └── 03_app_db_user.sql      # Least-privilege DB user
├── .github/workflows/
│   └── build-apk.yml           # GitHub Actions split-ABI Android APK build
└── SCHEMA_AND_API_ANALYSIS.md  # Full frontend-backend-database mapping guide
```

---

## Quick Start

### 1. Database (PostgreSQL 16)
Load `database/01_schema.sql` (and `02_first_admin.sql`) into a PostgreSQL 16 database, then ensure the `offices` contact columns and Collector QR `status_transitions` are present.

### 2. Backend (FastAPI)
```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate   |   Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Edit .env with your DATABASE_URL and SESSION_SECRET
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```
- **Health Check:** `GET /api/v1/health`
- **Swagger / OpenAPI Docs:** `GET /docs`

### 3. Mobile App (Flutter)
```bash
flutter pub get
# Android Emulator (defaults to http://10.0.2.2:8085):
flutter run
# Physical Device or Hosted Backend:
flutter run --dart-define=API_BASE_URL=https://<YOUR_API_HOST>
# Build Split-ABI Release APKs:
flutter build apk --split-per-abi --dart-define=API_BASE_URL=https://<YOUR_API_HOST>
```

---

## Demo Credentials
- **Admin:** `admin@peramman.com` / `Peramman@123`
- **Manager:** `M01_karthik` / `Peramman@123`
- **Collector:** `COL-M01-04` / `Peramman@123`

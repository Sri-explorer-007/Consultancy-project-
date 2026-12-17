# Peramman Parcel Service

Role-based parcel logistics application (**Admin**, **Manager**, **Collector**) built with **Flutter**, **FastAPI**, and **PostgreSQL 16**.

## Project Structure

```text
PERAMMAN_PARCEL_APP/
├── lib/                    # Flutter mobile application
│   ├── core/               # Theme, colors, typography, routes
│   ├── data/               # Models, REST repository, API client
│   ├── screens/            # Admin, Manager, Collector, and shared screens
│   ├── state/              # Provider state management
│   └── widgets/            # Reusable UI widgets & QR scanner view
├── backend/                # Python FastAPI REST API
│   ├── main.py             # FastAPI entrypoint, CORS, /api/v1/health
│   ├── database.py         # SQLAlchemy engine & PostgreSQL session setup
│   ├── models.py           # ORM models mapped to PostgreSQL tables
│   ├── serializers.py      # JSON response serializers
│   ├── db_helpers.py       # PostgreSQL session context & error helpers
│   ├── qr_service.py       # QR token generation & payload verification
│   ├── security.py         # bcrypt password hashing & signed Bearer tokens
│   ├── routers/            # auth.py, admin.py, parcels.py
│   ├── .env.example        # Environment variables template
│   └── requirements.txt    # Python dependencies
├── database/               # PostgreSQL 16 schema and setup scripts
│   ├── 01_schema.sql       # Tables, views, functions, triggers, constraints
│   ├── 02_first_admin.sql  # Initial admin account setup
│   ├── 03_app_db_user.sql  # Application database user setup
│   ├── 04_health_check.sql # Schema verification queries
│   ├── install.sh          # Database installation script
│   ├── backup.sh           # pg_dump backup script
│   └── restore.sh          # pg_restore / psql restore script
└── .github/workflows/
    └── build-apk.yml       # Split-ABI Android APK build workflow
```

## Getting Started

### 1. Database (PostgreSQL 16)
Load `database/01_schema.sql` and `database/02_first_admin.sql` into a PostgreSQL 16 database.

### 2. Backend (FastAPI)
```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate | Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
# Update .env with your DATABASE_URL and SESSION_SECRET
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```
- Health check: `GET /api/v1/health`
- API docs (Swagger): `GET /docs`

### 3. Mobile App (Flutter)
```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8085
```

To build release APKs:
```bash
flutter build apk --split-per-abi --dart-define=API_BASE_URL=https://your-api-host
```

# Peramman Parcel Service

Parcel booking, dispatch, and QR tracking app for Peramman Parcel Service. Built with Flutter for the mobile app, FastAPI for the backend API, and PostgreSQL 16 as the shared database.

## Setup

### 1. Database

Create a PostgreSQL 16 database and load the schema:

```bash
psql -U postgres -d parcel -f database/01_schema.sql
psql -U postgres -d parcel -f database/02_first_admin.sql
```

### 2. Backend API

```bash
cd backend
python -m venv .venv
# Windows: .venv\Scripts\activate
# Linux/macOS: source .venv/bin/activate
pip install -r requirements.txt
cp .env.example .env
```

Update `.env` with your `DATABASE_URL` and `SESSION_SECRET`, then start the server:

```bash
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```

API docs are available at `http://localhost:8085/docs` and the health endpoint is `GET /api/v1/health`.

### 3. Mobile App

```bash
flutter pub get
flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8085
```

To build release APKs for Android:

```bash
flutter build apk --split-per-abi --dart-define=API_BASE_URL=https://your-api-url
```

## Folders

- `lib/` - Flutter app screens, state management, models, and API client
- `backend/` - FastAPI routes, SQLAlchemy models, auth, and QR helpers
- `database/` - PostgreSQL schema, admin seed, and backup/restore scripts

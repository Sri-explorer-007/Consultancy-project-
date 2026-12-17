# Backend API

FastAPI service connected to PostgreSQL 16 using SQLAlchemy.

## Running locally

```bash
cd backend
python -m venv .venv
.venv\Scripts\activate   # Windows
# source .venv/bin/activate  # Linux/macOS
pip install -r requirements.txt
cp .env.example .env
```

Set `DATABASE_URL` and `SESSION_SECRET` in `.env`, then run:

```bash
uvicorn main:app --host 0.0.0.0 --port 8085 --reload
```

Swagger docs: `/docs`  
Health check: `/api/v1/health`

## Layout

- `main.py` - app startup, CORS config, router registration
- `database.py` & `models.py` - PostgreSQL connection and table models
- `routers/` - `auth.py`, `admin.py`, and `parcels.py`
- `serializers.py` - response formatting
- `security.py` - password hashing and token auth
- `qr_service.py` - QR token generation and scan lookup
- `db_helpers.py` - transaction context and PostgreSQL error handling

import os
import sys
from contextlib import asynccontextmanager

_BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)

from dotenv import load_dotenv
from fastapi import Depends, FastAPI
from fastapi.middleware.cors import CORSMiddleware
from fastapi.staticfiles import StaticFiles
from sqlalchemy import text
from sqlalchemy.orm import Session

from database import DATABASE_URL, engine, get_db
from routers import admin, auth, bills, parcels

load_dotenv(os.path.join(_BACKEND_DIR, ".env"))
load_dotenv()


@asynccontextmanager
async def lifespan(_app: FastAPI):
    with engine.connect() as conn:
        conn.execute(text("SELECT 1"))
    yield


app = FastAPI(title="Peramman Parcel Service API", version="3.0.0", lifespan=lifespan)

_extra_origins = [
    o.strip().rstrip("/")
    for o in os.getenv("CORS_ORIGINS", "").split(",")
    if o.strip()
]
_app_base = os.getenv("APP_BASE_URL", "").strip().rstrip("/")
if _app_base and _app_base not in _extra_origins:
    _extra_origins.append(_app_base)

app.add_middleware(
    CORSMiddleware,
    allow_origins=_extra_origins,
    allow_origin_regex=r"^http://(localhost|127\.0\.0\.1)(:\d{1,5})?$",
    allow_credentials=False,
    allow_methods=["GET", "POST", "PUT", "PATCH", "DELETE", "OPTIONS"],
    allow_headers=["Authorization", "Content-Type"],
)


@app.get("/api/v1/health", tags=["Health"])
def health(db: Session = Depends(get_db)):
    db.execute(text("SELECT 1"))
    return {
        "status": "ok",
        "api": "v1",
        "schema": "v3",
        "database": "postgresql" if DATABASE_URL.startswith("postgresql") else "sqlite",
        "qrTracking": "enabled",
    }


app.include_router(auth.router)
app.include_router(admin.router)
app.include_router(parcels.router)
app.include_router(bills.router)

_WEB_BUILD_DIR = os.path.abspath(os.path.join(_BACKEND_DIR, "..", "build", "web"))
if os.path.isdir(_WEB_BUILD_DIR):
    app.mount("/", StaticFiles(directory=_WEB_BUILD_DIR, html=True), name="frontend")


if __name__ == "__main__":
    import uvicorn

    uvicorn.run("main:app", host="0.0.0.0", port=int(os.getenv("PORT", "8085")))

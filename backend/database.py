import os
import sys

_BACKEND_DIR = os.path.dirname(os.path.abspath(__file__))
if _BACKEND_DIR not in sys.path:
    sys.path.insert(0, _BACKEND_DIR)

from dotenv import load_dotenv
from sqlalchemy import create_engine
from sqlalchemy.orm import DeclarativeBase, sessionmaker

load_dotenv(os.path.join(_BACKEND_DIR, ".env"))
load_dotenv()

raw_url = os.getenv("DATABASE_URL", "").strip()
if not raw_url:
    # Default to local SQLite database when no PostgreSQL URL is configured
    sqlite_path = os.path.join(_BACKEND_DIR, "peramman.db").replace("\\", "/")
    raw_url = f"sqlite:///{sqlite_path}"

# Normalize postgres:// / postgresql:// URLs to explicitly use installed psycopg2 driver (SQLAlchemy 2.0/2.1+)
if raw_url.startswith("postgres://"):
    DATABASE_URL = "postgresql+psycopg2://" + raw_url[len("postgres://") :]
elif raw_url.startswith("postgresql://"):
    DATABASE_URL = "postgresql+psycopg2://" + raw_url[len("postgresql://") :]
else:
    DATABASE_URL = raw_url

_engine_kwargs: dict = {"pool_pre_ping": True, "future": True}
if DATABASE_URL.startswith("sqlite"):
    _engine_kwargs["connect_args"] = {"check_same_thread": False}

engine = create_engine(DATABASE_URL, **_engine_kwargs)
SessionLocal = sessionmaker(autocommit=False, autoflush=False, bind=engine, future=True)


class Base(DeclarativeBase):
    pass


def get_db():
    db = SessionLocal()
    try:
        yield db
    finally:
        db.close()

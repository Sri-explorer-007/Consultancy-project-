import re
import secrets
from datetime import timedelta
from typing import Any

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel
from sqlalchemy import desc, or_
from sqlalchemy.exc import SQLAlchemyError
from sqlalchemy.orm import Session

from database import get_db
from db_helpers import normalize_phone, raise_pg_error, set_pg_actor
from models import PasswordResetOtp, User, utcnow
from security import (
    get_current_user,
    hash_otp,
    hash_password,
    sign_session_token,
    verify_password,
)
from serializers import serialize_user

router = APIRouter(prefix="/api/v1", tags=["Auth & Profile"])


class LoginBody(BaseModel):
    loginId: str
    password: str
    role: str | None = None


class ChangePasswordBody(BaseModel):
    currentPassword: str
    newPassword: str


class ForgotPasswordBody(BaseModel):
    contact: str


class ResetPasswordBody(BaseModel):
    contact: str
    otp: str
    newPassword: str


def _serialize_with_manager(db: Session, user: User) -> dict[str, Any]:
    user_map: dict[int, User] | None = None
    if user.manager_id:
        mgr = db.query(User).filter(User.id == user.manager_id).first()
        if mgr:
            user_map = {mgr.id: mgr}
    return serialize_user(user, user_map)


@router.post("/auth/login")
def login(body: LoginBody, db: Session = Depends(get_db)):
    ident = body.loginId.strip()
    if not ident or not body.password:
        raise HTTPException(status_code=400, detail="Login ID and password are required.")

    sanitized_ident = re.sub(r"[^A-Za-z0-9_.]", "_", ident)
    user = (
        db.query(User)
        .filter(
            or_(
                User.login_id.ilike(ident),
                User.login_id.ilike(sanitized_ident),
                User.email.ilike(ident),
            )
        )
        .first()
    )
    if not user:
        raise HTTPException(status_code=401, detail="Account not found. Use Admin-created credentials.")
    user_role = user.role
    if body.role and user_role != body.role.strip().lower():
        raise HTTPException(
            status_code=403,
            detail=f"This account belongs to {user_role.title()}, not {body.role.strip().title()}.",
        )
    if not user.is_active:
        raise HTTPException(status_code=403, detail="Account is currently Inactive. Contact Admin.")
    if not user.password_hash or not verify_password(body.password, user.password_hash):
        raise HTTPException(status_code=401, detail="Incorrect password. Please try again.")

    token = sign_session_token(user, user_role)
    return {"token": token, "user": _serialize_with_manager(db, user)}


@router.get("/profile")
def get_profile(
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    return {"user": _serialize_with_manager(db, me)}


@router.put("/profile")
def update_profile(
    payload: dict[str, Any],
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    set_pg_actor(db, me.id)
    if me.role == "admin" and isinstance(payload.get("name"), str) and payload["name"].strip():
        me.full_name = payload["name"].strip()
    if isinstance(payload.get("email"), str) and payload["email"].strip():
        me.email = payload["email"].strip()
    if isinstance(payload.get("phone"), str) and payload["phone"].strip():
        me.phone = normalize_phone(payload["phone"], me.phone)
    try:
        db.commit()
        db.refresh(me)
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"user": _serialize_with_manager(db, me)}


@router.post("/auth/change-password")
def change_password(
    body: ChangePasswordBody,
    me: User = Depends(get_current_user),
    db: Session = Depends(get_db),
):
    if len(body.newPassword) < 4:
        raise HTTPException(status_code=400, detail="Password must be at least 4 characters.")
    if not me.password_hash or not verify_password(body.currentPassword, me.password_hash):
        raise HTTPException(status_code=400, detail="Current password is incorrect.")
    set_pg_actor(db, me.id)
    me.password_hash = hash_password(body.newPassword)
    try:
        db.commit()
    except SQLAlchemyError as exc:
        db.rollback()
        raise_pg_error(exc)
    return {"ok": True}


@router.post("/auth/forgot-password")
def forgot_password(body: ForgotPasswordBody, db: Session = Depends(get_db)):
    ident = body.contact.strip()
    if not ident:
        raise HTTPException(status_code=400, detail="Contact email or mobile is required.")
    user = (
        db.query(User)
        .filter(
            or_(
                User.email.ilike(ident),
                User.login_id.ilike(ident),
                User.phone == normalize_phone(ident, ident),
            )
        )
        .first()
    )
    if user:
        otp = f"{100000 + secrets.randbelow(900000)}"
        now = utcnow()
        channel = "EMAIL" if "@" in ident else "SMS"
        db.add(
            PasswordResetOtp(
                user_id=user.id,
                channel=channel,
                code_hash=hash_otp(otp),
                created_at=now,
                expires_at=now + timedelta(minutes=15),
            )
        )
        db.commit()
    return {"message": "If an account matches, an OTP reset code has been dispatched."}


@router.post("/auth/reset-password")
def reset_password(body: ResetPasswordBody, db: Session = Depends(get_db)):
    if len(body.newPassword) < 4:
        raise HTTPException(status_code=400, detail="Password must be at least 4 characters.")
    ident = body.contact.strip()
    user = (
        db.query(User)
        .filter(
            or_(
                User.email.ilike(ident),
                User.login_id.ilike(ident),
                User.phone == normalize_phone(ident, ident),
            )
        )
        .first()
    )
    if not user:
        raise HTTPException(status_code=400, detail="Invalid or expired OTP.")
    rec = (
        db.query(PasswordResetOtp)
        .filter(
            PasswordResetOtp.user_id == user.id,
            PasswordResetOtp.used_at.is_(None),
            PasswordResetOtp.expires_at > utcnow(),
        )
        .order_by(desc(PasswordResetOtp.created_at))
        .first()
    )
    if not rec or rec.code_hash != hash_otp(body.otp.strip()):
        raise HTTPException(status_code=400, detail="Invalid or expired OTP.")

    set_pg_actor(db, user.id)
    user.password_hash = hash_password(body.newPassword)
    rec.used_at = utcnow()
    db.commit()
    return {"ok": True}

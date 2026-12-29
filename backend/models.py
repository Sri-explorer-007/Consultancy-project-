from datetime import date, datetime, time, timezone
from sqlalchemy import (
    BigInteger,
    Boolean,
    Column,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    Numeric,
    SmallInteger,
    String,
    Text,
    Time,
)
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import relationship

from database import Base


def utcnow() -> datetime:
    return datetime.now(timezone.utc)


class Role(Base):
    __tablename__ = "roles"

    id = Column(Integer, primary_key=True)
    name = Column(String(50), nullable=False, unique=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)


class Office(Base):
    __tablename__ = "offices"

    id = Column(Integer, primary_key=True)
    code = Column(String(20), nullable=False, unique=True)
    name = Column(String(100), nullable=False)
    address = Column(String(300), nullable=True)
    phone = Column(String(20), nullable=False, default="+91 98421 10001")
    email = Column(String(120), nullable=False, default="office@peramman.com")
    city = Column(String(80), nullable=False, default="Sivakasi")
    pincode = Column(String(12), nullable=False, default="626123")
    operating_hours = Column(String(60), nullable=False, default="08:00 AM - 09:00 PM")
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)


class Hub(Base):
    __tablename__ = "hubs"

    id = Column(Integer, primary_key=True)
    name = Column(String(100), nullable=False, unique=True)
    address = Column(String(300), nullable=True)
    phone = Column(String(16), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)


class User(Base):
    __tablename__ = "users"

    id = Column(Integer, primary_key=True)
    role_id = Column(Integer, ForeignKey("roles.id", ondelete="RESTRICT"), nullable=False)
    office_id = Column(Integer, ForeignKey("offices.id", ondelete="RESTRICT"), nullable=True)
    manager_id = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=True)
    login_id = Column(String(40), nullable=False, unique=True)
    email = Column(String(320), nullable=True, unique=True)
    phone = Column(String(16), nullable=False, unique=True)
    full_name = Column(String(100), nullable=False)
    password_hash = Column(String(255), nullable=False)
    access_scope = Column(String(6), nullable=False, default="OFFICE")
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)

    role_obj = relationship("Role", lazy="joined")
    office = relationship("Office", lazy="joined")

    @property
    def role(self) -> str:
        return self.role_obj.name.lower() if self.role_obj else "collector"


class PasswordResetOtp(Base):
    __tablename__ = "password_reset_otps"

    id = Column(BigInteger, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    channel = Column(String(5), nullable=False)
    code_hash = Column(String(64), nullable=False)
    attempts = Column(SmallInteger, nullable=False, default=0)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    expires_at = Column(DateTime(timezone=True), nullable=False)
    used_at = Column(DateTime(timezone=True), nullable=True)


class Notification(Base):
    __tablename__ = "notifications"

    id = Column(BigInteger, primary_key=True)
    user_id = Column(Integer, ForeignKey("users.id", ondelete="CASCADE"), nullable=False)
    title = Column(String(120), nullable=False)
    body = Column(String(400), nullable=True)
    is_read = Column(Boolean, nullable=False, default=False)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)


class SystemSetting(Base):
    __tablename__ = "system_settings"

    setting_key = Column(String(60), primary_key=True)
    setting_value = Column(String(500), nullable=False)
    updated_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=True)
    updated_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)


class Receiver(Base):
    __tablename__ = "receivers"

    id = Column(Integer, primary_key=True)
    full_name = Column(String(100), nullable=False)
    phone = Column(String(16), nullable=False)
    address = Column(String(300), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)


class CrackersShop(Base):
    __tablename__ = "crackers_shops"

    id = Column(Integer, primary_key=True)
    shop_code = Column(String(20), nullable=False, unique=True)
    office_id = Column(Integer, ForeignKey("offices.id", ondelete="RESTRICT"), nullable=False)
    manager_id = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False)
    name = Column(String(100), nullable=False)
    owner_name = Column(String(100), nullable=True)
    phone = Column(String(16), nullable=True)
    address = Column(String(300), nullable=True)
    pickup_from = Column(Time, nullable=True)
    pickup_to = Column(Time, nullable=True)
    verification_status = Column(String(8), nullable=False, default="PENDING")
    is_active = Column(Boolean, nullable=False, default=True)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)


class ParcelCategory(Base):
    __tablename__ = "parcel_categories"

    id = Column(Integer, primary_key=True)
    name = Column(String(20), nullable=False, unique=True)
    max_length_cm = Column(Numeric(7, 2), nullable=True)
    max_width_cm = Column(Numeric(7, 2), nullable=True)
    max_height_cm = Column(Numeric(7, 2), nullable=True)
    max_weight_kg = Column(Numeric(8, 3), nullable=True)
    is_active = Column(Boolean, nullable=False, default=True)


class ProductType(Base):
    __tablename__ = "product_types"

    id = Column(Integer, primary_key=True)
    name = Column(String(60), nullable=False, unique=True)
    is_active = Column(Boolean, nullable=False, default=True)


class PricingConfig(Base):
    __tablename__ = "pricing_configs"

    id = Column(Integer, primary_key=True)
    name = Column(String(100), nullable=False)
    effective_from = Column(Date, nullable=False, default=date.today)
    effective_to = Column(Date, nullable=True)
    volumetric_divisor = Column(Numeric(8, 2), nullable=True)
    rounding_mode = Column(String(7), nullable=False, default="NEAREST")
    rounding_step = Column(Numeric(6, 2), nullable=False, default=1)
    created_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False)
    created_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)


class RateSlab(Base):
    __tablename__ = "rate_slabs"

    id = Column(Integer, primary_key=True)
    pricing_config_id = Column(Integer, ForeignKey("pricing_configs.id", ondelete="RESTRICT"), nullable=False)
    category_id = Column(Integer, ForeignKey("parcel_categories.id", ondelete="RESTRICT"), nullable=True)
    min_distance_km = Column(Numeric(8, 2), nullable=False, default=0)
    max_distance_km = Column(Numeric(8, 2), nullable=True)
    min_weight_kg = Column(Numeric(8, 3), nullable=False, default=0)
    max_weight_kg = Column(Numeric(8, 3), nullable=True)
    base_charge = Column(Numeric(10, 2), nullable=False, default=0)
    per_kg = Column(Numeric(10, 4), nullable=False, default=0)
    per_km = Column(Numeric(10, 4), nullable=False, default=0)
    per_kg_km = Column(Numeric(10, 6), nullable=False, default=0)
    minimum_charge = Column(Numeric(10, 2), nullable=False, default=0)


class ParcelStatus(Base):
    __tablename__ = "parcel_statuses"

    id = Column(Integer, primary_key=True)
    code = Column(String(30), nullable=False, unique=True)
    label = Column(String(60), nullable=False)
    sort_order = Column(Integer, nullable=False, default=0)
    is_final = Column(Boolean, nullable=False, default=False)
    is_active = Column(Boolean, nullable=False, default=True)


class StatusTransition(Base):
    __tablename__ = "status_transitions"

    from_status_id = Column(Integer, ForeignKey("parcel_statuses.id", ondelete="RESTRICT"), primary_key=True)
    to_status_id = Column(Integer, ForeignKey("parcel_statuses.id", ondelete="RESTRICT"), primary_key=True)
    applies_to = Column(String(4), nullable=False, default="ANY")


class OfficeTrackingCounter(Base):
    __tablename__ = "office_tracking_counters"

    office_id = Column(Integer, ForeignKey("offices.id", ondelete="RESTRICT"), primary_key=True)
    last_number = Column(BigInteger, nullable=False, default=0)


class Parcel(Base):
    __tablename__ = "parcels"

    id = Column(BigInteger, primary_key=True)
    tracking_id = Column(String(24), nullable=False, unique=True)
    qr_code = Column(UUID(as_uuid=False), nullable=False, unique=True)
    office_id = Column(Integer, ForeignKey("offices.id", ondelete="RESTRICT"), nullable=False)
    entry_type = Column(String(12), nullable=False)
    destination_type = Column(String(4), nullable=False)
    booked_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False)
    crackers_shop_id = Column(Integer, ForeignKey("crackers_shops.id", ondelete="RESTRICT"), nullable=True)
    hub_id = Column(Integer, ForeignKey("hubs.id", ondelete="RESTRICT"), nullable=True)
    receiver_id = Column(Integer, ForeignKey("receivers.id", ondelete="RESTRICT"), nullable=True)
    product_type_id = Column(Integer, ForeignKey("product_types.id", ondelete="RESTRICT"), nullable=False)
    category_id = Column(Integer, ForeignKey("parcel_categories.id", ondelete="RESTRICT"), nullable=False)
    pricing_config_id = Column(Integer, ForeignKey("pricing_configs.id", ondelete="RESTRICT"), nullable=False)
    rate_slab_id = Column(Integer, ForeignKey("rate_slabs.id", ondelete="RESTRICT"), nullable=False)
    current_status_id = Column(Integer, ForeignKey("parcel_statuses.id", ondelete="RESTRICT"), nullable=False)
    assigned_collector_id = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=True)
    cancelled_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=True)
    sender_name = Column(String(100), nullable=False)
    sender_phone = Column(String(16), nullable=False)
    receiver_name = Column(String(100), nullable=False)
    receiver_phone = Column(String(16), nullable=False)
    delivery_address = Column(String(300), nullable=True)
    description = Column(String(300), nullable=True)
    quantity = Column(SmallInteger, nullable=False, default=1)
    length_cm = Column(Numeric(7, 2), nullable=False)
    width_cm = Column(Numeric(7, 2), nullable=False)
    height_cm = Column(Numeric(7, 2), nullable=False)
    weight_kg = Column(Numeric(8, 3), nullable=False)
    distance_km = Column(Numeric(8, 2), nullable=False, default=0)
    chargeable_weight_kg = Column(Numeric(8, 3), nullable=False)
    booked_charge = Column(Numeric(10, 2), nullable=False)
    additional_charge = Column(Numeric(10, 2), nullable=False, default=0)
    price_breakdown = Column(JSONB, nullable=False)
    assigned_at = Column(DateTime(timezone=True), nullable=True)
    cancelled_at = Column(DateTime(timezone=True), nullable=True)
    cancel_reason = Column(String(200), nullable=True)
    booked_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    status_obj = relationship("ParcelStatus", lazy="joined")
    category_obj = relationship("ParcelCategory", lazy="joined")
    product_type_obj = relationship("ProductType", lazy="joined")
    history = relationship(
        "ParcelStatusHistory",
        back_populates="parcel",
        order_by="ParcelStatusHistory.changed_at",
    )


class ParcelStatusHistory(Base):
    __tablename__ = "parcel_status_history"

    id = Column(BigInteger, primary_key=True)
    parcel_id = Column(BigInteger, ForeignKey("parcels.id", ondelete="RESTRICT"), nullable=False)
    status_id = Column(Integer, ForeignKey("parcel_statuses.id", ondelete="RESTRICT"), nullable=False)
    changed_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False)
    location_text = Column(String(120), nullable=True)
    scanned_by_qr = Column(Boolean, nullable=False, default=False)
    remarks = Column(String(300), nullable=True)
    changed_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)

    parcel = relationship("Parcel", back_populates="history")
    status_obj = relationship("ParcelStatus", lazy="joined")


class MessageTemplate(Base):
    __tablename__ = "message_templates"

    id = Column(Integer, primary_key=True)
    name = Column(String(60), nullable=False, unique=True)
    status_id = Column(Integer, ForeignKey("parcel_statuses.id", ondelete="RESTRICT"), nullable=False)
    channel = Column(String(8), nullable=False)
    body = Column(String(600), nullable=False)
    include_tracking_id = Column(Boolean, nullable=False, default=False)
    is_active = Column(Boolean, nullable=False, default=True)


class ParcelBill(Base):
    __tablename__ = "parcel_bills"

    id = Column(BigInteger, primary_key=True)
    parcel_id = Column(BigInteger, ForeignKey("parcels.id", ondelete="RESTRICT"), nullable=False, unique=True)
    lr_number = Column(String(32), nullable=False, unique=True)
    payment_status = Column(String(16), nullable=False, default="PAID")
    freight_charge = Column(Numeric(10, 2), nullable=False, default=0)
    loading_charge = Column(Numeric(10, 2), nullable=False, default=0)
    unloading_charge = Column(Numeric(10, 2), nullable=False, default=0)
    pickup_charge = Column(Numeric(10, 2), nullable=False, default=0)
    door_delivery_charge = Column(Numeric(10, 2), nullable=False, default=0)
    other_charge = Column(Numeric(10, 2), nullable=False, default=0)
    additional_charge = Column(Numeric(10, 2), nullable=False, default=0)
    subtotal = Column(Numeric(10, 2), nullable=False, default=0)
    discount_amount = Column(Numeric(10, 2), nullable=False, default=0)
    grand_total = Column(Numeric(10, 2), nullable=False, default=0)
    amount_in_words = Column(String(300), nullable=False)
    items_json = Column(JSONB, nullable=False, default=list)
    company_snapshot = Column(JSONB, nullable=False, default=dict)
    sender_snapshot = Column(JSONB, nullable=False, default=dict)
    receiver_snapshot = Column(JSONB, nullable=False, default=dict)
    terms_snapshot = Column(JSONB, nullable=False, default=list)
    generated_by = Column(Integer, ForeignKey("users.id", ondelete="RESTRICT"), nullable=False)
    generated_at = Column(DateTime(timezone=True), default=utcnow, nullable=False)
    updated_at = Column(DateTime(timezone=True), default=utcnow, onupdate=utcnow, nullable=False)

    parcel = relationship("Parcel", lazy="joined")

import io
import os
from decimal import Decimal, InvalidOperation, ROUND_HALF_UP
from typing import Any
from xml.sax.saxutils import escape as xml_escape

import qrcode
from fastapi import HTTPException
from reportlab.graphics.shapes import Drawing, Line, Rect
from reportlab.lib import colors
from reportlab.lib.enums import TA_CENTER, TA_LEFT, TA_RIGHT
from reportlab.lib.pagesizes import A4
from reportlab.lib.styles import ParagraphStyle, getSampleStyleSheet
from reportlab.lib.units import mm
from reportlab.pdfbase import pdfmetrics
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.platypus import (
    Image as RLImage,
    KeepTogether,
    Paragraph,
    SimpleDocTemplate,
    Spacer,
    Table,
    TableStyle,
)
from sqlalchemy.orm import Session

from db_helpers import format_tracking_id, map_status_label_to_flutter
from models import CrackersShop, Hub, Office, Parcel, ParcelBill, SystemSetting, User

TWO_DP = Decimal("0.01")

DEFAULT_COMPANY_SETTINGS: dict[str, str] = {
    "company_name": "PERAMMAN PARCEL SERVICE",
    "company_gstin": "33AAQNP6050C2Z6",
    "company_reg_address": "19, Kennet Cross Rd, Ellis Nagar, Madurai - 625016",
    "company_contact": "0452-4231359 / +91 96775 57999",
}

DEFAULT_BILL_TERMS: list[str] = [
    "Consignments are carried at the owner's risk.",
    "If value of goods is above ₹2,000/-, it must be insured by the consignor; otherwise the company will not take any responsibility in case of claim.",
    "Luggage / parcel should be collected within 24 hours of its arrival, failing which the management is not responsible for the delivery.",
    "Demurrage charge per day ₹10/- per parcel after 7 days of receipt of the parcel.",
    "If consignments are not taken delivery within 30 days, they will be auctioned without any intimation to the consignor or consignee.",
    "Cash, glass, liquid, jewels, lottery, explosive materials, and other restricted items are not accepted; if booked without knowledge, we will not take any responsibility.",
    "The company is not responsible for any breakable items; they will be booked only at the owner's risk.",
]

_ONES = [
    "", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine",
    "Ten", "Eleven", "Twelve", "Thirteen", "Fourteen", "Fifteen", "Sixteen",
    "Seventeen", "Eighteen", "Nineteen",
]
_TENS = [
    "", "", "Twenty", "Thirty", "Forty", "Fifty", "Sixty", "Seventy", "Eighty", "Ninety",
]


def to_decimal(value: Any, field_name: str = "charge") -> Decimal:
    if value is None or value == "":
        return Decimal("0.00")
    try:
        dec = Decimal(str(value)).quantize(TWO_DP, rounding=ROUND_HALF_UP)
    except (InvalidOperation, ValueError, TypeError) as exc:
        raise HTTPException(status_code=400, detail=f"Invalid numeric value for {field_name}.") from exc
    if dec < Decimal("0.00"):
        raise HTTPException(status_code=400, detail=f"{field_name.replace('_', ' ').title()} cannot be negative.")
    return dec


def _under_thousand_words(n: int) -> str:
    parts: list[str] = []
    if n >= 100:
        parts.append(f"{_ONES[n // 100]} Hundred")
        n %= 100
    if n >= 20:
        parts.append(_TENS[n // 10])
        if n % 10:
            parts.append(_ONES[n % 10])
    elif n > 0:
        parts.append(_ONES[n])
    return " ".join(parts)


def _int_to_indian_words(n: int) -> str:
    if n == 0:
        return "Zero"
    parts: list[str] = []
    crore = n // 10_000_000
    n %= 10_000_000
    lakh = n // 100_000
    n %= 100_000
    thousand = n // 1_000
    n %= 1_000

    if crore:
        parts.append(f"{_int_to_indian_words(crore)} Crore")
    if lakh:
        parts.append(f"{_under_thousand_words(lakh)} Lakh")
    if thousand:
        parts.append(f"{_under_thousand_words(thousand)} Thousand")
    if n:
        parts.append(_under_thousand_words(n))
    return " ".join(parts)


def amount_to_inr_words(amount: Decimal) -> str:
    quantized = amount.quantize(TWO_DP, rounding=ROUND_HALF_UP)
    rupees = int(quantized)
    paise = int((quantized - Decimal(rupees)) * 100)
    rupee_words = _int_to_indian_words(rupees)
    if paise > 0:
        paise_words = _under_thousand_words(paise)
        return f"Rupees {rupee_words} and {paise_words} Paise Only"
    return f"Rupees {rupee_words} Only"


def format_inr(amount: Decimal | float | int, symbol: str = "₹") -> str:
    dec = Decimal(str(amount)).quantize(TWO_DP, rounding=ROUND_HALF_UP)
    whole_str, frac_str = f"{dec:.2f}".split(".")
    if len(whole_str) > 3:
        last3 = whole_str[-3:]
        rest = whole_str[:-3]
        groups: list[str] = []
        while len(rest) > 2:
            groups.insert(0, rest[-2:])
            rest = rest[:-2]
        if rest:
            groups.insert(0, rest)
        whole_formatted = ",".join(groups) + "," + last3
    else:
        whole_formatted = whole_str
    return f"{symbol}{whole_formatted}.{frac_str}"


def build_lr_number(office: Office | None, parcel: Parcel) -> str:
    raw_code = (office.code if office and office.code else "PPS").strip()
    alpha = "".join(ch for ch in raw_code if ch.isalpha()) or "PPS"
    prefix = alpha[:3].capitalize()
    return f"{prefix}{int(parcel.id):08d}"


def get_company_bill_config(db: Session) -> dict[str, Any]:
    rows = {r.setting_key: r.setting_value for r in db.query(SystemSetting).all()}
    company = {
        "company_name": (rows.get("company_name") or DEFAULT_COMPANY_SETTINGS["company_name"]).strip(),
        "gstin": (rows.get("company_gstin") or DEFAULT_COMPANY_SETTINGS["company_gstin"]).strip(),
        "reg_office_address": (rows.get("company_reg_address") or DEFAULT_COMPANY_SETTINGS["company_reg_address"]).strip(),
        "contact_numbers": (rows.get("company_contact") or DEFAULT_COMPANY_SETTINGS["company_contact"]).strip(),
    }
    terms: list[str] = []
    for idx in range(1, 8):
        key = f"bill_term_{idx}"
        val = (rows.get(key) or DEFAULT_BILL_TERMS[idx - 1]).strip()
        if val:
            terms.append(val)
    return {"company": company, "terms": terms}


def assert_can_access_parcel_bill(me: User, parcel: Parcel) -> None:
    if me.role == "collector":
        raise HTTPException(
            status_code=403,
            detail="Collectors are not authorized to generate or view parcel bills.",
        )
    if me.role == "manager":
        same_office = me.office_id is not None and parcel.office_id == me.office_id
        if parcel.booked_by != me.id and not same_office:
            raise HTTPException(
                status_code=403,
                detail="Unauthorized: you can only access bills for parcels within your branch.",
            )


def validate_parcel_for_billing(parcel: Parcel | None) -> Parcel:
    if not parcel:
        raise HTTPException(status_code=404, detail="Parcel not found.")
    status_code = parcel.status_obj.code if parcel.status_obj else ""
    if parcel.cancelled_at is not None or status_code == "CANCELLED":
        raise HTTPException(status_code=400, detail="Cannot generate a bill for a cancelled parcel.")
    if not parcel.tracking_id or parcel.tracking_id.upper() == "PENDING":
        raise HTTPException(status_code=400, detail="Parcel is not confirmed yet.")
    if not (parcel.sender_name or "").strip():
        raise HTTPException(status_code=400, detail="Missing sender details on parcel record.")
    if not (parcel.receiver_name or "").strip():
        raise HTTPException(status_code=400, detail="Missing receiver details on parcel record.")
    return parcel


def compute_bill_totals(
    *,
    freight_charge: Decimal,
    loading_charge: Decimal,
    unloading_charge: Decimal,
    pickup_charge: Decimal,
    door_delivery_charge: Decimal,
    other_charge: Decimal,
    additional_charge: Decimal,
    discount_amount: Decimal,
) -> tuple[Decimal, Decimal, str]:
    subtotal = (
        freight_charge
        + loading_charge
        + unloading_charge
        + pickup_charge
        + door_delivery_charge
        + other_charge
        + additional_charge
    ).quantize(TWO_DP, rounding=ROUND_HALF_UP)
    if discount_amount > subtotal:
        raise HTTPException(status_code=400, detail="Discount cannot exceed subtotal.")
    grand_total = (subtotal - discount_amount).quantize(TWO_DP, rounding=ROUND_HALF_UP)
    return subtotal, grand_total, amount_to_inr_words(grand_total)


def build_parcel_snapshots(
    parcel: Parcel,
    db: Session,
    custom_items: list[dict[str, Any]] | None = None,
) -> tuple[dict[str, Any], dict[str, Any], dict[str, Any], list[str], list[dict[str, Any]]]:
    cfg = get_company_bill_config(db)
    office = db.query(Office).filter(Office.id == parcel.office_id).first()
    shop = db.query(CrackersShop).filter(CrackersShop.id == parcel.crackers_shop_id).first() if parcel.crackers_shop_id else None
    hub = db.query(Hub).filter(Hub.id == parcel.hub_id).first() if parcel.hub_id else None

    branch_parts = []
    if office:
        if office.address:
            branch_parts.append(office.address.strip())
        city_pin = " - ".join(p for p in [office.city, office.pincode] if p)
        if city_pin and (not office.address or office.city not in office.address):
            branch_parts.append(city_pin)
    branch_address = ", ".join(branch_parts) if branch_parts else cfg["company"]["reg_office_address"]

    company_snapshot = {
        **cfg["company"],
        "branch_name": office.name if office else "Main Branch",
        "branch_code": office.code if office else "PER",
        "branch_address": branch_address,
        "branch_phone": office.phone if office and office.phone else cfg["company"]["contact_numbers"],
    }

    sender_shop_name = shop.name if shop else parcel.sender_name
    sender_contact = shop.owner_name if (shop and shop.owner_name) else parcel.sender_name
    sender_addr = (shop.address if shop and shop.address else None) or branch_address
    sender_snapshot = {
        "shop_name": sender_shop_name,
        "contact_person": sender_contact,
        "phone": parcel.sender_phone,
        "address": sender_addr,
        "branch_info": office.name if office else "Booking Branch",
    }

    dest_hub_name = hub.name if hub else ("Chennai Door Delivery" if parcel.destination_type == "HOME" else "Destination Hub")
    recv_addr = parcel.delivery_address or (hub.address if hub and hub.address else dest_hub_name)
    receiver_snapshot = {
        "name": parcel.receiver_name,
        "contact_person": parcel.receiver_name,
        "phone": parcel.receiver_phone,
        "address": recv_addr,
        "destination_hub": dest_hub_name,
    }

    items: list[dict[str, Any]] = []
    if custom_items:
        for idx, raw in enumerate(custom_items, start=1):
            w = float(to_decimal(raw.get("weight_kg") or raw.get("weightKg"), f"item_{idx}_weight"))
            q = int(raw.get("quantity") or raw.get("no_of_parcels") or 1)
            desc_val = str(raw.get("description") or "").strip()
            if w <= 0 or q <= 0 or not desc_val:
                raise HTTPException(status_code=400, detail=f"Invalid weight, quantity, or description on item row {idx}.")
            items.append({"weight_kg": round(w, 3), "quantity": q, "description": desc_val})
    else:
        prod_name = parcel.product_type_obj.name if parcel.product_type_obj else "Parcel"
        raw_desc = (parcel.description or "").strip()
        if raw_desc and raw_desc.lower() != prod_name.lower():
            full_desc = f"{prod_name} — {raw_desc}"
        else:
            full_desc = prod_name
        items.append(
            {
                "weight_kg": round(float(parcel.weight_kg), 3),
                "quantity": int(parcel.quantity),
                "description": full_desc,
            }
        )

    return company_snapshot, sender_snapshot, receiver_snapshot, cfg["terms"], items


def serialize_bill(bill: ParcelBill, parcel: Parcel, tracking_url: str) -> dict[str, Any]:
    status_code = parcel.status_obj.code if parcel.status_obj else "ORDER_PLACED"
    parcel_status = map_status_label_to_flutter(status_code, parcel.status_obj.label if parcel.status_obj else "Booked")
    display_status = "Booked" if parcel_status in ("Order Placed", "Pending") else parcel_status

    booked_dt = parcel.booked_at
    bill_dt = bill.generated_at or booked_dt
    items = bill.items_json if isinstance(bill.items_json, list) else []
    total_weight = round(sum(float(i.get("weight_kg", 0)) for i in items), 3) if items else float(parcel.weight_kg)
    total_parcels = sum(int(i.get("quantity", 0)) for i in items) if items else int(parcel.quantity)

    return {
        "bill_id": str(bill.id),
        "parcel_id": str(parcel.id),
        "lr_number": bill.lr_number,
        "tracking_id": format_tracking_id(parcel.tracking_id),
        "qr_payload": tracking_url,
        "qr_token": str(parcel.qr_code),
        "bill_date": bill_dt.strftime("%d-%m-%Y") if bill_dt else "",
        "booking_date": booked_dt.strftime("%d-%m-%Y") if booked_dt else "",
        "booking_date_display": booked_dt.strftime("%d %b %Y") if booked_dt else "",
        "booking_time": booked_dt.strftime("%I:%M %p") if booked_dt else "",
        "payment_status": bill.payment_status,
        "parcel_status": display_status,
        "company": bill.company_snapshot or {},
        "sender": bill.sender_snapshot or {},
        "receiver": bill.receiver_snapshot or {},
        "items": items,
        "total_weight_kg": total_weight,
        "total_parcels": total_parcels,
        "charges": {
            "freight_charge": float(bill.freight_charge),
            "loading_charge": float(bill.loading_charge),
            "unloading_charge": float(bill.unloading_charge),
            "pickup_charge": float(bill.pickup_charge),
            "door_delivery_charge": float(bill.door_delivery_charge),
            "other_charge": float(bill.other_charge),
            "additional_charge": float(bill.additional_charge),
            "subtotal": float(bill.subtotal),
            "discount_amount": float(bill.discount_amount),
            "grand_total": float(bill.grand_total),
        },
        "amount_in_words": bill.amount_in_words,
        "terms": bill.terms_snapshot if isinstance(bill.terms_snapshot, list) else DEFAULT_BILL_TERMS,
        "pdf_filename": f"Peramman_Parcel_Bill_{bill.lr_number}.pdf",
    }


_FONT_CACHE: tuple[str, str, str] | None = None


def _ensure_pdf_fonts() -> tuple[str, str, str]:
    """Register a Unicode TrueType font pair supporting ₹ (U+20B9) when available."""
    global _FONT_CACHE
    if _FONT_CACHE is not None:
        return _FONT_CACHE

    candidates = [
        (r"C:\Windows\Fonts\segoeui.ttf", r"C:\Windows\Fonts\segoeuib.ttf"),
        (r"C:\Windows\Fonts\arial.ttf", r"C:\Windows\Fonts\arialbd.ttf"),
        ("/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf", "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"),
        ("/usr/share/fonts/truetype/liberation/LiberationSans-Regular.ttf", "/usr/share/fonts/truetype/liberation/LiberationSans-Bold.ttf"),
        ("/usr/share/fonts/truetype/noto/NotoSans-Regular.ttf", "/usr/share/fonts/truetype/noto/NotoSans-Bold.ttf"),
    ]
    for reg_path, bold_path in candidates:
        if os.path.isfile(reg_path) and os.path.isfile(bold_path):
            try:
                reg_font = TTFont("BillSans", reg_path)
                bold_font = TTFont("BillSans-Bold", bold_path)
                has_rupee = 0x20B9 in getattr(reg_font.face, "charWidths", {})
                pdfmetrics.registerFont(reg_font)
                pdfmetrics.registerFont(bold_font)
                symbol = "₹" if has_rupee else "Rs. "
                _FONT_CACHE = ("BillSans", "BillSans-Bold", symbol)
                return _FONT_CACHE
            except Exception:
                continue

    _FONT_CACHE = ("Helvetica", "Helvetica-Bold", "Rs. ")
    return _FONT_CACHE


def _build_logo_drawing() -> Drawing:
    d = Drawing(32, 32)
    d.add(Rect(0, 0, 32, 32, rx=6, ry=6, fillColor=colors.HexColor("#F1F5F9"), strokeColor=colors.HexColor("#DCE4F2"), strokeWidth=0.8))
    d.add(Rect(10, 8, 15, 15, rx=2, ry=2, fillColor=colors.HexColor("#E09132"), strokeColor=colors.HexColor("#B46914"), strokeWidth=0.7))
    d.add(Line(10, 16, 25, 16, strokeColor=colors.HexColor("#B46914"), strokeWidth=0.8))
    d.add(Line(17.5, 16, 17.5, 23, strokeColor=colors.HexColor("#FDE68A"), strokeWidth=1.4))
    d.add(Line(3, 18, 8, 18, strokeColor=colors.HexColor("#0043AA"), strokeWidth=1.3))
    d.add(Line(5, 14, 8, 14, strokeColor=colors.HexColor("#0043AA"), strokeWidth=1.3))
    return d


def _build_qr_image(payload: str, size_mm: float = 24.0) -> RLImage:
    qr = qrcode.QRCode(version=None, error_correction=qrcode.constants.ERROR_CORRECT_M, box_size=8, border=1)
    qr.add_data(payload)
    qr.make(fit=True)
    pil_img = qr.make_image(fill_color="#0B1D3A", back_color="white")
    buf = io.BytesIO()
    pil_img.save(buf, format="PNG")
    buf.seek(0)
    return RLImage(buf, width=size_mm * mm, height=size_mm * mm)


def render_bill_pdf(bill_data: dict[str, Any]) -> bytes:
    font_reg, font_bold, curr = _ensure_pdf_fonts()

    def clean_text(val: Any) -> str:
        s = str(val if val is not None else "")
        if curr != "₹":
            s = s.replace("₹", "Rs. ")
        return xml_escape(s)

    navy = colors.HexColor("#0B1D3A")
    cobalt = colors.HexColor("#0043AA")
    muted = colors.HexColor("#475569")
    border_col = colors.HexColor("#DCE4F2")
    soft_bg = colors.HexColor("#F1F6FD")
    total_bg = colors.HexColor("#DCE6FF")
    paid_bg = colors.HexColor("#DCFCE7")
    paid_fg = colors.HexColor("#15803D")
    warn_bg = colors.HexColor("#FEF3C7")
    warn_fg = colors.HexColor("#B45309")

    base_styles = getSampleStyleSheet()
    st_normal = ParagraphStyle("BillNormal", parent=base_styles["Normal"], fontName=font_reg, fontSize=8.8, leading=12, textColor=navy)
    st_muted = ParagraphStyle("BillMuted", parent=st_normal, textColor=muted, fontSize=8.3, leading=11.5)
    st_bold = ParagraphStyle("BillBold", parent=st_normal, fontName=font_bold, fontSize=9.2, leading=12.5)
    st_title = ParagraphStyle("BillTitle", parent=st_normal, fontName=font_bold, fontSize=13.5, leading=16, textColor=navy)
    st_right = ParagraphStyle("BillRight", parent=st_normal, alignment=TA_RIGHT)
    st_right_bold = ParagraphStyle("BillRightBold", parent=st_bold, alignment=TA_RIGHT)
    st_section = ParagraphStyle("BillSection", parent=st_bold, fontSize=9.5, textColor=cobalt, spaceAfter=2)
    st_term = ParagraphStyle("BillTerm", parent=st_normal, fontSize=7.8, leading=10.8, textColor=muted)
    st_center = ParagraphStyle("BillCenter", parent=st_normal, alignment=TA_CENTER, fontSize=8.3, leading=11.5, textColor=muted)
    st_center_bold = ParagraphStyle("BillCenterBold", parent=st_bold, alignment=TA_CENTER, fontSize=9.0, leading=12.5, textColor=navy)

    buf = io.BytesIO()
    page_w, _ = A4
    margin = 13 * mm
    usable_w = page_w - 2 * margin

    doc = SimpleDocTemplate(
        buf,
        pagesize=A4,
        leftMargin=margin,
        rightMargin=margin,
        topMargin=12 * mm,
        bottomMargin=14 * mm,
        title=f"Parcel Bill - {bill_data.get('lr_number', '')}",
        author=str(bill_data.get("company", {}).get("company_name", "Peramman Parcel Service")),
    )

    story: list[Any] = []
    comp = bill_data.get("company", {})
    sender = bill_data.get("sender", {})
    receiver = bill_data.get("receiver", {})
    charges = bill_data.get("charges", {})
    items = bill_data.get("items", [])
    pay_status = str(bill_data.get("payment_status", "PAID")).upper()
    pay_bg = paid_bg if pay_status == "PAID" else warn_bg
    pay_hex = "#15803D" if pay_status == "PAID" else "#B45309"

    # 1. Company Header
    title_block = Paragraph(
        f"<b>{clean_text(comp.get('company_name', 'PERAMMAN PARCEL SERVICE'))}</b><br/>"
        f"<font size='8' color='#64748B'>GSTIN: {clean_text(comp.get('gstin', ''))}</font>",
        st_title,
    )
    date_block = Paragraph(
        f"<font size='8' color='#64748B'>Bill Date</font><br/>"
        f"<b>{clean_text(bill_data.get('bill_date', ''))}</b>",
        st_right,
    )
    hdr_top = Table(
        [[_build_logo_drawing(), title_block, date_block]],
        colWidths=[13 * mm, usable_w - 48 * mm, 35 * mm],
    )
    hdr_top.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 0),
                ("RIGHTPADDING", (0, 0), (-1, -1), 0),
                ("TOPPADDING", (0, 0), (-1, -1), 0),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
            ]
        )
    )
    story.append(hdr_top)
    story.append(
        Paragraph(
            f"Reg. Office: {clean_text(comp.get('reg_office_address', ''))}<br/>"
            f"Branch: {clean_text(comp.get('branch_address', ''))}<br/>"
            f"Ph: <b>{clean_text(comp.get('contact_numbers', ''))}</b>",
            st_muted,
        )
    )
    story.append(Spacer(1, 3 * mm))

    # 2. FROM & TO Two-Column Section
    from_para = Paragraph(
        f"<font color='#0043AA'><b>FROM (Sender)</b></font><br/>"
        f"<b>{clean_text(sender.get('shop_name', ''))}</b><br/>"
        f"Contact: <b>{clean_text(sender.get('contact_person', ''))}</b><br/>"
        f"Ph: {clean_text(sender.get('phone', ''))}<br/>"
        f"{clean_text(sender.get('address', ''))}<br/>"
        f"<font color='#0B1D3A'><b>{clean_text(sender.get('branch_info', ''))}</b></font>",
        st_normal,
    )
    to_para = Paragraph(
        f"<font color='#0043AA'><b>TO (Receiver)</b></font><br/>"
        f"<b>{clean_text(receiver.get('name', ''))}</b><br/>"
        f"Contact: <b>{clean_text(receiver.get('contact_person', ''))}</b><br/>"
        f"Ph: {clean_text(receiver.get('phone', ''))}<br/>"
        f"{clean_text(receiver.get('address', ''))}<br/>"
        f"<font color='#0B1D3A'><b>{clean_text(receiver.get('destination_hub', ''))}</b></font>",
        st_normal,
    )
    col_gap = 4 * mm
    half_w = (usable_w - col_gap) / 2.0
    party_tbl = Table([[from_para, "", to_para]], colWidths=[half_w, col_gap, half_w])
    party_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (0, 0), soft_bg),
                ("BACKGROUND", (2, 0), (2, 0), soft_bg),
                ("BOX", (0, 0), (0, 0), 0.7, border_col),
                ("BOX", (2, 0), (2, 0), 0.7, border_col),
                ("VALIGN", (0, 0), (-1, -1), "TOP"),
                ("LEFTPADDING", (0, 0), (0, 0), 8),
                ("RIGHTPADDING", (0, 0), (0, 0), 8),
                ("LEFTPADDING", (2, 0), (2, 0), 8),
                ("RIGHTPADDING", (2, 0), (2, 0), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 7),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 7),
            ]
        )
    )
    story.append(party_tbl)
    story.append(Spacer(1, 3.5 * mm))

    # 3. LR Number, Tracking ID, Booking Date/Time, Status & QR Code
    lr_col = Paragraph(
        f"<font size='7.8' color='#64748B'>LR Number</font><br/>"
        f"<font size='11'><b>{clean_text(bill_data.get('lr_number', ''))}</b></font><br/><br/>"
        f"<font size='7.8' color='#64748B'>Booking Date &amp; Time</font><br/>"
        f"<b>{clean_text(bill_data.get('booking_date', ''))} · {clean_text(bill_data.get('booking_time', ''))}</b>",
        st_normal,
    )
    trk_col = Paragraph(
        f"<font size='7.8' color='#64748B'>Tracking ID</font><br/>"
        f"<font size='10' color='#0043AA'><b>{clean_text(bill_data.get('tracking_id', ''))}</b></font><br/><br/>"
        f"<font size='7.8' color='#64748B'>Status</font><br/>"
        f"<font color='{pay_hex}'><b>[{clean_text(pay_status)}]</b></font> &nbsp; "
        f"<font color='#0043AA'><b>[{clean_text(bill_data.get('parcel_status', 'Booked'))}]</b></font>",
        st_normal,
    )
    qr_img = _build_qr_image(str(bill_data.get("qr_payload") or bill_data.get("tracking_id") or ""), size_mm=22.0)
    qr_box = Table(
        [[qr_img], [Paragraph("<b>Scan QR</b>", ParagraphStyle("QrCap", parent=st_center, fontSize=7.5, textColor=navy))]],
        colWidths=[27 * mm],
    )
    qr_box.setStyle(
        TableStyle(
            [
                ("ALIGN", (0, 0), (-1, -1), "CENTER"),
                ("BACKGROUND", (0, 0), (-1, -1), soft_bg),
                ("BOX", (0, 0), (-1, -1), 0.7, border_col),
                ("TOPPADDING", (0, 0), (-1, 0), 4),
                ("BOTTOMPADDING", (0, -1), (-1, -1), 3),
            ]
        )
    )
    meta_tbl = Table(
        [[lr_col, trk_col, qr_box]],
        colWidths=[(usable_w - 30 * mm) * 0.48, (usable_w - 30 * mm) * 0.52, 30 * mm],
    )
    meta_tbl.setStyle(
        TableStyle(
            [
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LINEABOVE", (0, 0), (-1, 0), 0.6, border_col),
                ("LINEBELOW", (0, 0), (-1, 0), 0.6, border_col),
                ("TOPPADDING", (0, 0), (-1, -1), 6),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 6),
                ("LEFTPADDING", (0, 0), (-1, -1), 2),
                ("RIGHTPADDING", (0, 0), (-1, -1), 2),
            ]
        )
    )
    story.append(meta_tbl)
    story.append(Spacer(1, 3.5 * mm))

    # 4. Parcel Details Table (repeatRows=1 for multi-page support)
    item_rows: list[list[Any]] = [
        [
            Paragraph("<b>Weight Kg.</b>", st_bold),
            Paragraph("<b>No. of Parcels</b>", st_bold),
            Paragraph("<b>Description</b>", st_bold),
        ]
    ]
    for it in items:
        w_val = f"{float(it.get('weight_kg', 0)):g}"
        q_val = str(int(it.get("quantity", 1)))
        item_rows.append(
            [
                Paragraph(clean_text(w_val), st_normal),
                Paragraph(clean_text(q_val), st_normal),
                Paragraph(clean_text(it.get("description", "")), st_normal),
            ]
        )

    items_tbl = Table(
        item_rows,
        colWidths=[34 * mm, 36 * mm, usable_w - 70 * mm],
        repeatRows=1,
    )
    items_tbl.setStyle(
        TableStyle(
            [
                ("BACKGROUND", (0, 0), (-1, 0), soft_bg),
                ("GRID", (0, 0), (-1, -1), 0.6, border_col),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -1), 5),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 5),
            ]
        )
    )
    story.append(items_tbl)

    tot_wt = f"{float(bill_data.get('total_weight_kg', 0)):.1f} kg"
    tot_qty = str(int(bill_data.get("total_parcels", 0)))
    totals_strip = Table(
        [[
            Paragraph(f"<b>Total Weight: {clean_text(tot_wt)}</b>", st_bold),
            Paragraph(f"<b>Total Number of Parcels: {clean_text(tot_qty)}</b>", st_right_bold),
        ]],
        colWidths=[usable_w * 0.5, usable_w * 0.5],
    )
    totals_strip.setStyle(
        TableStyle(
            [
                ("TOPPADDING", (0, 0), (-1, -1), 4),
                ("BOTTOMPADDING", (0, 0), (-1, -1), 4),
                ("LINEBELOW", (0, 0), (-1, 0), 0.6, border_col),
            ]
        )
    )
    story.append(totals_strip)
    story.append(Spacer(1, 3 * mm))

    # 5. Charges Breakdown
    badge_tbl = Table([[Paragraph(f"<b>{clean_text(pay_status)}</b>", ParagraphStyle("PayPill", parent=st_center, fontName=font_bold, fontSize=7.8, textColor=paid_fg if pay_status == "PAID" else warn_fg))]], colWidths=[18 * mm])
    badge_tbl.setStyle(TableStyle([("BACKGROUND", (0, 0), (-1, -1), pay_bg), ("BOX", (0, 0), (-1, -1), 0.5, border_col), ("TOPPADDING", (0, 0), (-1, -1), 2), ("BOTTOMPADDING", (0, 0), (-1, -1), 2)]))

    chg_hdr = Table([[Paragraph("<b>Charges Breakdown</b>", st_bold), badge_tbl]], colWidths=[usable_w - 20 * mm, 20 * mm])
    chg_hdr.setStyle(TableStyle([("VALIGN", (0, 0), (-1, -1), "MIDDLE"), ("LEFTPADDING", (0, 0), (-1, -1), 0), ("RIGHTPADDING", (0, 0), (-1, -1), 0)]))

    charge_lines = [
        ("Freight Charges", charges.get("freight_charge", 0)),
        ("Loading Charges", charges.get("loading_charge", 0)),
        ("Unloading Charges", charges.get("unloading_charge", 0)),
        ("Pick Up Charges", charges.get("pickup_charge", 0)),
        ("Door Delivery Charges", charges.get("door_delivery_charge", 0)),
        ("Other Charges", charges.get("other_charge", 0)),
        ("Additional Charges", charges.get("additional_charge", 0)),
    ]
    c_rows: list[list[Any]] = []
    for label, amt in charge_lines:
        c_rows.append([Paragraph(clean_text(label), st_muted), Paragraph(clean_text(format_inr(amt, curr)), st_right)])

    c_rows.append([Paragraph("<b>Subtotal</b>", st_bold), Paragraph(f"<b>{clean_text(format_inr(charges.get('subtotal', 0), curr))}</b>", st_right_bold)])
    c_rows.append([Paragraph("Discount", st_muted), Paragraph(clean_text(format_inr(charges.get("discount_amount", 0), curr)), st_right)])
    c_rows.append([
        Paragraph("<font size='10.5'><b>Grand Total</b></font>", st_bold),
        Paragraph(f"<font size='12'><b>{clean_text(format_inr(charges.get('grand_total', 0), curr))}</b></font>", st_right_bold),
    ])

    sub_idx = len(c_rows) - 3
    grand_idx = len(c_rows) - 1
    chg_tbl = Table(c_rows, colWidths=[usable_w * 0.62, usable_w * 0.38])
    chg_tbl.setStyle(
        TableStyle(
            [
                ("LINEABOVE", (0, 0), (-1, 0), 0.6, border_col),
                ("LINEBELOW", (0, 0), (-1, -2), 0.4, colors.HexColor("#EEF2F6")),
                ("BACKGROUND", (0, sub_idx), (-1, sub_idx), soft_bg),
                ("BACKGROUND", (0, grand_idx), (-1, grand_idx), total_bg),
                ("BOX", (0, grand_idx), (-1, grand_idx), 0.8, colors.HexColor("#B9CEFF")),
                ("VALIGN", (0, 0), (-1, -1), "MIDDLE"),
                ("LEFTPADDING", (0, 0), (-1, -1), 8),
                ("RIGHTPADDING", (0, 0), (-1, -1), 8),
                ("TOPPADDING", (0, 0), (-1, -2), 3.5),
                ("BOTTOMPADDING", (0, 0), (-1, -2), 3.5),
                ("TOPPADDING", (0, grand_idx), (-1, grand_idx), 6),
                ("BOTTOMPADDING", (0, grand_idx), (-1, grand_idx), 6),
            ]
        )
    )
    story.append(KeepTogether([chg_hdr, Spacer(1, 1.5 * mm), chg_tbl]))
    story.append(Spacer(1, 3.5 * mm))

    # 6. Terms & Conditions
    terms = bill_data.get("terms") or DEFAULT_BILL_TERMS
    term_flowables: list[Any] = [Paragraph("<b>Terms &amp; Conditions</b>", st_section)]
    for idx, t_str in enumerate(terms, start=1):
        term_flowables.append(Paragraph(f"{idx}. {clean_text(t_str)}", st_term))
    story.append(KeepTogether(term_flowables))
    story.append(Spacer(1, 4 * mm))

    # 7. Footer (Amount in Words + Computer Generated Bill)
    footer_block = KeepTogether(
        [
            Paragraph(f"<b>Total Amount in Words: {clean_text(bill_data.get('amount_in_words', ''))}</b>", st_center_bold),
            Spacer(1, 1.2 * mm),
            Paragraph("<b>Computer Generated Bill</b>", st_center_bold),
            Paragraph("This bill does not require a physical signature.", st_center),
            Paragraph(
                f"{clean_text(comp.get('company_name', 'Peramman Parcel Service')).title()} · "
                f"Ph: {clean_text(comp.get('contact_numbers', ''))}",
                st_center,
            ),
        ]
    )
    story.append(footer_block)

    def _draw_page_footer(canvas, doc_obj):
        canvas.saveState()
        canvas.setFont(font_reg, 7.5)
        canvas.setFillColor(muted)
        canvas.drawRightString(
            page_w - margin,
            7 * mm,
            f"LR: {bill_data.get('lr_number', '')}  |  Page {canvas.getPageNumber()}",
        )
        canvas.restoreState()

    doc.build(story, onFirstPage=_draw_page_footer, onLaterPages=_draw_page_footer)
    return buf.getvalue()

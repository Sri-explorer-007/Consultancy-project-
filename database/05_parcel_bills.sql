-- 05_parcel_bills.sql
-- Non-destructive migration for parcel consignment bills and company bill settings.

BEGIN;

CREATE TABLE IF NOT EXISTS public.parcel_bills (
    id bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    parcel_id bigint NOT NULL UNIQUE REFERENCES public.parcels(id) ON DELETE RESTRICT,
    lr_number character varying(32) NOT NULL UNIQUE,
    payment_status character varying(16) NOT NULL DEFAULT 'PAID',
    freight_charge numeric(10,2) NOT NULL DEFAULT 0,
    loading_charge numeric(10,2) NOT NULL DEFAULT 0,
    unloading_charge numeric(10,2) NOT NULL DEFAULT 0,
    pickup_charge numeric(10,2) NOT NULL DEFAULT 0,
    door_delivery_charge numeric(10,2) NOT NULL DEFAULT 0,
    other_charge numeric(10,2) NOT NULL DEFAULT 0,
    additional_charge numeric(10,2) NOT NULL DEFAULT 0,
    subtotal numeric(10,2) NOT NULL DEFAULT 0,
    discount_amount numeric(10,2) NOT NULL DEFAULT 0,
    grand_total numeric(10,2) NOT NULL DEFAULT 0,
    amount_in_words character varying(300) NOT NULL,
    items_json jsonb NOT NULL DEFAULT '[]'::jsonb,
    company_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
    sender_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
    receiver_snapshot jsonb NOT NULL DEFAULT '{}'::jsonb,
    terms_snapshot jsonb NOT NULL DEFAULT '[]'::jsonb,
    generated_by integer NOT NULL REFERENCES public.users(id) ON DELETE RESTRICT,
    generated_at timestamp with time zone NOT NULL DEFAULT now(),
    updated_at timestamp with time zone NOT NULL DEFAULT now(),
    CONSTRAINT parcel_bills_payment_status_check CHECK (payment_status IN ('PAID', 'TO PAY', 'UNPAID')),
    CONSTRAINT parcel_bills_non_negative_check CHECK (
        freight_charge >= 0 AND loading_charge >= 0 AND unloading_charge >= 0 AND
        pickup_charge >= 0 AND door_delivery_charge >= 0 AND other_charge >= 0 AND
        additional_charge >= 0 AND subtotal >= 0 AND discount_amount >= 0 AND grand_total >= 0
    )
);

CREATE INDEX IF NOT EXISTS idx_parcel_bills_parcel_id ON public.parcel_bills(parcel_id);
CREATE INDEX IF NOT EXISTS idx_parcel_bills_lr_number ON public.parcel_bills(lr_number);

DROP TRIGGER IF EXISTS t_bills_updated_at ON public.parcel_bills;
CREATE TRIGGER t_bills_updated_at
    BEFORE UPDATE ON public.parcel_bills
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

DROP TRIGGER IF EXISTS t_audit_parcel_bills ON public.parcel_bills;
CREATE TRIGGER t_audit_parcel_bills
    AFTER INSERT OR UPDATE OR DELETE ON public.parcel_bills
    FOR EACH ROW EXECUTE FUNCTION public.audit_row();

INSERT INTO public.system_settings (setting_key, setting_value)
VALUES
    ('company_name', 'PERAMMAN PARCEL SERVICE'),
    ('company_gstin', '33AAQNP6050C2Z6'),
    ('company_reg_address', '19, Kennet Cross Rd, Ellis Nagar, Madurai - 625016'),
    ('company_contact', '0452-4231359 / +91 96775 57999'),
    ('bill_term_1', 'Consignments are carried at the owner''s risk.'),
    ('bill_term_2', 'If value of goods is above ₹2,000/-, it must be insured by the consignor; otherwise the company will not take any responsibility in case of claim.'),
    ('bill_term_3', 'Luggage / parcel should be collected within 24 hours of its arrival, failing which the management is not responsible for the delivery.'),
    ('bill_term_4', 'Demurrage charge per day ₹10/- per parcel after 7 days of receipt of the parcel.'),
    ('bill_term_5', 'If consignments are not taken delivery within 30 days, they will be auctioned without any intimation to the consignor or consignee.'),
    ('bill_term_6', 'Cash, glass, liquid, jewels, lottery, explosive materials, and other restricted items are not accepted; if booked without knowledge, we will not take any responsibility.'),
    ('bill_term_7', 'The company is not responsible for any breakable items; they will be booked only at the owner''s risk.')
ON CONFLICT (setting_key) DO NOTHING;

COMMIT;

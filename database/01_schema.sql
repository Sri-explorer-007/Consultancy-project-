-- Peramman Parcel Service - PostgreSQL 16 Database Schema
-- Includes 28 normalized tables, GiST exclusion constraints, PL/pgSQL triggers, and reporting views.

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: public; Type: SCHEMA; Schema: -; Owner: -
--

-- *not* creating schema, since initdb creates it


--
-- Name: SCHEMA public; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON SCHEMA public IS '';


--
-- Name: btree_gist; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS btree_gist WITH SCHEMA public;


--
-- Name: EXTENSION btree_gist; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION btree_gist IS 'support for indexing common datatypes in GiST';


--
-- Name: pg_stat_statements; Type: EXTENSION; Schema: -; Owner: -
--

CREATE EXTENSION IF NOT EXISTS pg_stat_statements WITH SCHEMA public;


--
-- Name: EXTENSION pg_stat_statements; Type: COMMENT; Schema: -; Owner: -
--

COMMENT ON EXTENSION pg_stat_statements IS 'track planning and execution statistics of all SQL statements executed';


--
-- Name: admin_only(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.admin_only() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN PERFORM require_admin(); IF tg_op = 'DELETE' THEN RETURN old; END IF; RETURN new; END $$;


--
-- Name: app_role(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.app_role() RETURNS text
    LANGUAGE plpgsql STABLE
    AS $$ DECLARE v TEXT; BEGIN SELECT r.name INTO v FROM users u JOIN roles r ON r.id = u.role_id WHERE u.id = app_user_id(); RETURN v; END $$;


--
-- Name: app_user_id(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.app_user_id() RETURNS integer
    LANGUAGE sql STABLE
    AS $$ SELECT NULLIF(CURRENT_SETTING('app.user_id', true), '')::INTEGER $$;


--
-- Name: audit_row(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.audit_row() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE o JSONB := CASE WHEN tg_op <> 'INSERT' THEN to_jsonb(old) - 'password_hash' END;
        n JSONB := CASE WHEN tg_op <> 'DELETE' THEN to_jsonb(new) - 'password_hash' END;
BEGIN
  INSERT INTO audit_log(user_id, table_name, record_id, action, old_value, new_value)
  VALUES (app_user_id(), tg_table_name, COALESCE(COALESCE(n, o)->>'id', COALESCE(n, o)->>'setting_key'), tg_op, o, n);
  RETURN NULL;
END $$;


--
-- Name: calc_parcel_charge(integer, numeric, numeric, numeric, numeric, numeric); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.calc_parcel_charge(p_category integer, p_l numeric, p_w numeric, p_h numeric, p_weight numeric, p_distance numeric, OUT config_id integer, OUT slab_id integer, OUT chargeable numeric, OUT charge numeric, OUT breakdown jsonb) RETURNS record
    LANGUAGE plpgsql STABLE
    AS $$
DECLARE c pricing_configs%rowtype; s rate_slabs%rowtype; vol NUMERIC := 0; raw NUMERIC; unrounded NUMERIC;
BEGIN
  SELECT * INTO c FROM pricing_configs
   WHERE effective_from <= CURRENT_DATE AND (effective_to IS NULL OR effective_to >= CURRENT_DATE)
   ORDER BY effective_from DESC LIMIT 1;
  IF NOT found THEN RAISE EXCEPTION 'No active price list. Admin must set one before booking.'; END IF;
  IF c.volumetric_divisor IS NOT NULL THEN vol := p_l * p_w * p_h / c.volumetric_divisor; END IF;
  chargeable := GREATEST(p_weight, vol);
  SELECT * INTO s FROM rate_slabs
   WHERE pricing_config_id = c.id AND (category_id IS NULL OR category_id = p_category)
     AND p_distance >= min_distance_km AND (max_distance_km IS NULL OR p_distance < max_distance_km)
     AND chargeable >= min_weight_kg  AND (max_weight_kg   IS NULL OR chargeable < max_weight_kg)
   ORDER BY (category_id IS NOT NULL) DESC, min_distance_km DESC, min_weight_kg DESC LIMIT 1;
  IF NOT found THEN
    RAISE EXCEPTION 'No rate slab covers distance % km and weight % kg', p_distance, chargeable;
  END IF;
  raw := s.base_charge + s.per_kg*chargeable + s.per_km*p_distance + s.per_kg_km*chargeable*p_distance;
  unrounded := GREATEST(raw, s.minimum_charge);
  charge := CASE c.rounding_mode
              WHEN 'UP'   THEN ceil(unrounded / c.rounding_step)  * c.rounding_step
              WHEN 'DOWN' THEN floor(unrounded / c.rounding_step) * c.rounding_step
              ELSE             round(unrounded / c.rounding_step) * c.rounding_step END;
  config_id := c.id; slab_id := s.id;
  breakdown := jsonb_build_object('actual_weight_kg', p_weight, 'volumetric_weight_kg', round(vol,3),
    'chargeable_weight_kg', chargeable, 'distance_km', p_distance, 'base', s.base_charge,
    'per_kg', s.per_kg, 'per_km', s.per_km, 'per_kg_km', s.per_kg_km, 'minimum_charge', s.minimum_charge,
    'before_rounding', round(unrounded,4), 'rounding_mode', c.rounding_mode, 'rounding_step', c.rounding_step,
    'final_charge', charge);
END $$;


--
-- Name: collection_check(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.collection_check() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM parcels p WHERE p.id = new.parcel_id AND p.crackers_shop_id = new.crackers_shop_id
                  AND p.assigned_collector_id = new.collected_by) THEN
    RAISE EXCEPTION 'Collection must be recorded by the assigned Collector for this shop';
  END IF;
  RETURN new;
END $$;


--
-- Name: corrections_before_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.corrections_before_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  PERFORM require_admin();
  IF app_user_id() IS NULL THEN RAISE EXCEPTION 'app.user_id is not set'; END IF;
  SELECT COALESCE((SELECT new_charge FROM parcel_charge_corrections WHERE parcel_id = new.parcel_id ORDER BY id DESC LIMIT 1),
                  (SELECT booked_charge FROM parcels WHERE id = new.parcel_id))
    INTO new.old_charge;
  RETURN new;
END $$;


--
-- Name: forbid_change(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.forbid_change() RETURNS trigger
    LANGUAGE plpgsql
    AS $$ BEGIN RAISE EXCEPTION '% rows cannot be % (history is kept)', tg_table_name, lower(tg_op); END $$;


--
-- Name: notification_before_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.notification_before_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE ph VARCHAR(16);
BEGIN
  IF app_user_id() IS NULL OR app_role() IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'Only Admin can send customer messages';
  END IF;
  SELECT receiver_phone INTO ph FROM parcels WHERE id = new.parcel_id;
  new.recipient_phone := ph;
  new.triggered_by := app_user_id();
  RETURN new;
END $$;


--
-- Name: offices_after_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.offices_after_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN INSERT INTO office_tracking_counters(office_id) VALUES (new.id); RETURN new; END $$;


--
-- Name: parcels_after_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.parcels_after_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  INSERT INTO parcel_status_history(parcel_id, status_id, changed_by, location_text, scanned_by_qr)
  VALUES (new.id, new.current_status_id, new.booked_by,
          NULLIF(CURRENT_SETTING('app.scan_location', true), ''),
          COALESCE(CURRENT_SETTING('app.scanned', true), '') = 'true');
  RETURN new;
END $$;


--
-- Name: parcels_after_update(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.parcels_after_update() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF new.current_status_id <> old.current_status_id THEN
    INSERT INTO parcel_status_history(parcel_id, status_id, changed_by, location_text, scanned_by_qr)
    VALUES (new.id, new.current_status_id, app_user_id(),
            NULLIF(CURRENT_SETTING('app.scan_location', true), ''),
            COALESCE(CURRENT_SETTING('app.scanned', true), '') = 'true');
  END IF;
  RETURN new;
END $$;


--
-- Name: parcels_before_insert(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.parcels_before_insert() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE cat parcel_categories%rowtype; rc receivers%rowtype; r record; n BIGINT;
        v_code TEXT; v_prefix TEXT; mr TEXT; mo INTEGER; s_first INTEGER;
BEGIN
  IF app_user_id() IS NOT NULL THEN
    IF app_role() IS DISTINCT FROM 'MANAGER' THEN RAISE EXCEPTION 'Only a Manager can register parcels'; END IF;
    IF app_user_id() <> new.booked_by THEN RAISE EXCEPTION 'booked_by must be the logged-in Manager'; END IF;
  END IF;
  SELECT ro.name, u.office_id INTO mr, mo FROM users u JOIN roles ro ON ro.id = u.role_id WHERE u.id = new.booked_by;
  IF mr IS DISTINCT FROM 'MANAGER' THEN RAISE EXCEPTION 'booked_by must be a Manager'; END IF;
  IF mo IS DISTINCT FROM new.office_id THEN RAISE EXCEPTION 'A Manager can only book into his own office'; END IF;

  SELECT * INTO cat FROM parcel_categories WHERE id = new.category_id;
  IF cat.max_weight_kg IS NOT NULL AND new.weight_kg > cat.max_weight_kg THEN
    RAISE EXCEPTION '% kg is above the % limit of % kg', new.weight_kg, cat.name, cat.max_weight_kg;
  END IF;
  IF (cat.max_length_cm IS NOT NULL AND new.length_cm > cat.max_length_cm)
  OR (cat.max_width_cm  IS NOT NULL AND new.width_cm  > cat.max_width_cm)
  OR (cat.max_height_cm IS NOT NULL AND new.height_cm > cat.max_height_cm) THEN
    RAISE EXCEPTION 'Dimensions are above the % limit', cat.name;
  END IF;

  IF new.receiver_id IS NOT NULL THEN
    SELECT * INTO rc FROM receivers WHERE id = new.receiver_id AND is_active;
    IF NOT found THEN RAISE EXCEPTION 'Receiver is not registered by Admin'; END IF;
    new.receiver_name := rc.full_name; new.receiver_phone := rc.phone;
  END IF;

  IF new.destination_type = 'HUB' AND NOT EXISTS (SELECT 1 FROM hubs WHERE id = new.hub_id AND is_active) THEN
    RAISE EXCEPTION 'Destination hub is not active';
  END IF;

  SELECT * INTO r FROM calc_parcel_charge(new.category_id, new.length_cm, new.width_cm, new.height_cm,
                                          new.weight_kg, new.distance_km);
  new.pricing_config_id := r.config_id; new.rate_slab_id := r.slab_id;
  new.chargeable_weight_kg := r.chargeable; new.booked_charge := r.charge; new.price_breakdown := r.breakdown;
  new.additional_charge := 0;

  UPDATE office_tracking_counters SET last_number = last_number + 1
   WHERE office_id = new.office_id RETURNING last_number INTO n;
  IF n IS NULL THEN RAISE EXCEPTION 'Office has no tracking counter'; END IF;
  SELECT code INTO v_code FROM offices WHERE id = new.office_id;
  SELECT setting_value INTO v_prefix FROM system_settings WHERE setting_key = 'tracking_prefix';
  new.tracking_id := v_prefix || '_' || v_code || '_' || lpad(n::TEXT, 6, '0');
  new.qr_code := gen_random_uuid();

  SELECT id INTO s_first FROM parcel_statuses WHERE code = 'ORDER_PLACED';
  new.current_status_id := s_first;
  new.booked_at := now();
  new.assigned_collector_id := NULL; new.assigned_at := NULL;
  new.cancelled_at := NULL; new.cancelled_by := NULL; new.cancel_reason := NULL;
  RETURN new;
END $$;


--
-- Name: parcels_before_update(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.parcels_before_update() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE keep TEXT[] := ARRAY['current_status_id','assigned_collector_id','assigned_at',
                             'cancelled_at','cancelled_by','cancel_reason','updated_at'];
        s_order INTEGER := (SELECT id FROM parcel_statuses WHERE code = 'ORDER_PLACED');
        s_assigned INTEGER := (SELECT id FROM parcel_statuses WHERE code = 'ASSIGNED');
        uo INTEGER;
BEGIN
  IF (to_jsonb(new) - keep) IS DISTINCT FROM (to_jsonb(old) - keep) THEN
    RAISE EXCEPTION 'Booked parcels cannot be edited';
  END IF;
  IF old.cancelled_at IS NOT NULL THEN RAISE EXCEPTION 'Parcel % is cancelled', old.tracking_id; END IF;

  -- Collector assignment: only the parcel's Manager, only to a Collector under that Manager
  IF new.assigned_collector_id IS DISTINCT FROM old.assigned_collector_id THEN
    IF app_role() IS DISTINCT FROM 'MANAGER' THEN RAISE EXCEPTION 'Only the Manager can assign a Collector'; END IF;
    SELECT office_id INTO uo FROM users WHERE id = app_user_id();
    IF uo IS DISTINCT FROM new.office_id THEN RAISE EXCEPTION 'Parcel is outside your office'; END IF;
    IF NOT EXISTS (SELECT 1 FROM users c JOIN roles r ON r.id = c.role_id
                    WHERE c.id = new.assigned_collector_id AND r.name = 'COLLECTOR'
                      AND c.manager_id = app_user_id() AND c.is_active) THEN
      RAISE EXCEPTION 'Collector is not listed under this Manager';
    END IF;
    IF old.current_status_id NOT IN (s_order, s_assigned) THEN
      RAISE EXCEPTION 'Collector can only be changed before collection';
    END IF;
    new.assigned_at := now();
    IF old.current_status_id = s_order THEN new.current_status_id := s_assigned; END IF;
  END IF;

  -- Stage change: role must be allowed to set it, transition must be allowed, office and assignment checked
  IF new.current_status_id <> old.current_status_id THEN
    IF app_user_id() IS NULL THEN RAISE EXCEPTION 'app.user_id is not set'; END IF;
    IF NOT EXISTS (SELECT 1 FROM status_roles sr JOIN users u ON u.role_id = sr.role_id
                    WHERE sr.status_id = new.current_status_id AND u.id = app_user_id()) THEN
      RAISE EXCEPTION 'Your role cannot set this stage';
    END IF;
    IF NOT EXISTS (SELECT 1 FROM status_transitions t
                    WHERE t.from_status_id = old.current_status_id AND t.to_status_id = new.current_status_id
                      AND (t.applies_to = 'ANY' OR t.applies_to = new.destination_type)) THEN
      RAISE EXCEPTION 'This stage change is not allowed for this parcel';
    END IF;
    IF app_role() IN ('MANAGER','COLLECTOR') THEN
      SELECT office_id INTO uo FROM users WHERE id = app_user_id();
      IF uo IS DISTINCT FROM new.office_id THEN RAISE EXCEPTION 'Parcel is outside your office'; END IF;
    END IF;
    IF app_role() = 'COLLECTOR' AND new.assigned_collector_id IS DISTINCT FROM app_user_id() THEN
      RAISE EXCEPTION 'Parcel is not assigned to you';
    END IF;
  END IF;

  -- Cancellation: Manager or Admin only, recorded by the same user
  IF new.cancelled_at IS NOT NULL AND old.cancelled_at IS NULL THEN
    IF app_role() NOT IN ('MANAGER','ADMIN') THEN RAISE EXCEPTION 'Only Manager or Admin can cancel'; END IF;
    IF new.cancelled_by IS DISTINCT FROM app_user_id() THEN RAISE EXCEPTION 'cancelled_by must be you'; END IF;
  END IF;

  new.updated_at := now();
  RETURN new;
END $$;


--
-- Name: require_admin(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.require_admin() RETURNS void
    LANGUAGE plpgsql STABLE
    AS $$
BEGIN
  IF app_user_id() IS NOT NULL AND app_role() IS DISTINCT FROM 'ADMIN' THEN
    RAISE EXCEPTION 'Only Admin can change this data';
  END IF;
END $$;


--
-- Name: set_updated_at(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.set_updated_at() RETURNS trigger
    LANGUAGE plpgsql
    AS $$ BEGIN new.updated_at := now(); RETURN new; END $$;


--
-- Name: shops_check(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.shops_check() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
DECLARE r TEXT; o INTEGER;
BEGIN
  PERFORM require_admin();
  SELECT ro.name, u.office_id INTO r, o FROM users u JOIN roles ro ON ro.id = u.role_id WHERE u.id = new.manager_id;
  IF r IS DISTINCT FROM 'MANAGER' OR o IS DISTINCT FROM new.office_id THEN
    RAISE EXCEPTION 'Shop Manager must be a Manager of the same office';
  END IF;
  new.updated_at := now();
  RETURN new;
END $$;


--
-- Name: users_before_write(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.users_before_write() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
declare rname text; mrole text; moffice int;
begin
  if tg_op = 'UPDATE' and app_user_id() = old.id and app_role() is distinct from 'ADMIN' then
    if (to_jsonb(new) - 'password_hash' - 'updated_at' - 'email' - 'phone' - 'last_login_at')
       is distinct from
       (to_jsonb(old) - 'password_hash' - 'updated_at' - 'email' - 'phone' - 'last_login_at') then
      raise exception 'Only Admin can change this user';
    end if;
  elsif tg_op = 'INSERT' or app_user_id() is not null then
    perform require_admin();
  end if;
  select name into rname from roles where id = new.role_id;
  if rname = 'ADMIN' then
    new.office_id := null; new.manager_id := null; new.access_scope := 'ALL';
  elsif rname = 'MANAGER' then
    if new.office_id is null then raise exception 'Manager needs an office'; end if;
    new.manager_id := null; new.access_scope := 'OFFICE';
  elsif rname = 'COLLECTOR' then
    if new.office_id is null or new.manager_id is null then
      raise exception 'Collector needs an office and a Manager';
    end if;
    select r.name, m.office_id into mrole, moffice
      from users m join roles r on r.id = m.role_id where m.id = new.manager_id;
    if mrole is distinct from 'MANAGER' or moffice is distinct from new.office_id then
      raise exception 'Collector''s Manager must be a Manager of the same office';
    end if;
    new.access_scope := 'OFFICE';
  end if;
  new.updated_at := now();
  return new;
end $$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: audit_log; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.audit_log (
    id bigint NOT NULL,
    user_id integer,
    table_name character varying(60) NOT NULL,
    record_id character varying(40),
    action character varying(6) NOT NULL,
    old_value jsonb,
    new_value jsonb,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT audit_log_action_check CHECK (((action)::text = ANY (ARRAY[('INSERT'::character varying)::text, ('UPDATE'::character varying)::text, ('DELETE'::character varying)::text])))
);


--
-- Name: audit_log_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.audit_log ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.audit_log_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: collection_records; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.collection_records (
    id bigint NOT NULL,
    parcel_id bigint NOT NULL,
    crackers_shop_id integer NOT NULL,
    collected_by integer NOT NULL,
    responsible_person character varying(100),
    remarks character varying(300),
    collected_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: collection_records_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.collection_records ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.collection_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: crackers_shops; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.crackers_shops (
    id integer NOT NULL,
    shop_code character varying(20) NOT NULL,
    office_id integer NOT NULL,
    manager_id integer NOT NULL,
    name character varying(100) NOT NULL,
    owner_name character varying(100),
    phone character varying(16),
    address character varying(300),
    pickup_from time without time zone,
    pickup_to time without time zone,
    verification_status character varying(8) DEFAULT 'PENDING'::character varying NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT crackers_shops_check CHECK (((pickup_to IS NULL) OR (pickup_from IS NULL) OR (pickup_to > pickup_from))),
    CONSTRAINT crackers_shops_name_check CHECK ((btrim((name)::text) <> ''::text)),
    CONSTRAINT crackers_shops_phone_check CHECK (((phone)::text ~ '^\+91[6-9][0-9]{9}$'::text)),
    CONSTRAINT crackers_shops_shop_code_check CHECK (((shop_code)::text ~ '^SHP-[A-Z]{3}-[0-9]{2,6}$'::text)),
    CONSTRAINT crackers_shops_verification_status_check CHECK (((verification_status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('VERIFIED'::character varying)::text])))
);


--
-- Name: TABLE crackers_shops; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.crackers_shops IS 'Shops registered by Admin. Each shop has exactly one Manager.';


--
-- Name: crackers_shops_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.crackers_shops ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.crackers_shops_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: device_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.device_tokens (
    id integer NOT NULL,
    user_id integer NOT NULL,
    push_token character varying(256) NOT NULL,
    platform character varying(7) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT device_tokens_platform_check CHECK (((platform)::text = ANY (ARRAY[('ANDROID'::character varying)::text, ('IOS'::character varying)::text, ('WEB'::character varying)::text])))
);


--
-- Name: device_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.device_tokens ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.device_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: hubs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.hubs (
    id integer NOT NULL,
    name character varying(100) NOT NULL,
    address character varying(300),
    phone character varying(16),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    location character varying(100) DEFAULT ''::character varying NOT NULL,
    CONSTRAINT hubs_name_check CHECK ((btrim((name)::text) <> ''::text)),
    CONSTRAINT hubs_phone_check CHECK (((phone)::text ~ '^\+91[6-9][0-9]{9}$'::text))
);


--
-- Name: hubs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.hubs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.hubs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: message_templates; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.message_templates (
    id integer NOT NULL,
    name character varying(60) NOT NULL,
    status_id integer NOT NULL,
    channel character varying(8) NOT NULL,
    body character varying(600) NOT NULL,
    include_tracking_id boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    manager_label character varying(120) DEFAULT ''::character varying NOT NULL,
    trigger_events jsonb DEFAULT '[]'::jsonb NOT NULL,
    CONSTRAINT message_templates_body_check CHECK ((btrim((body)::text) <> ''::text)),
    CONSTRAINT message_templates_channel_check CHECK (((channel)::text = ANY (ARRAY[('SMS'::character varying)::text, ('WHATSAPP'::character varying)::text]))),
    CONSTRAINT message_templates_name_check CHECK ((btrim((name)::text) <> ''::text))
);


--
-- Name: message_templates_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.message_templates ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.message_templates_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: notification_logs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notification_logs (
    id bigint NOT NULL,
    parcel_id bigint NOT NULL,
    template_id integer NOT NULL,
    triggered_by integer NOT NULL,
    recipient_phone character varying(16) NOT NULL,
    message_text character varying(800) NOT NULL,
    delivery_status character varying(7) DEFAULT 'PENDING'::character varying NOT NULL,
    sent_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT notification_logs_delivery_status_check CHECK (((delivery_status)::text = ANY (ARRAY[('PENDING'::character varying)::text, ('SENT'::character varying)::text, ('FAILED'::character varying)::text])))
);


--
-- Name: TABLE notification_logs; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.notification_logs IS 'Customer messages. Admin only. Always sent to the parcel receiver.';


--
-- Name: notification_logs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.notification_logs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.notification_logs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: notifications; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.notifications (
    id bigint NOT NULL,
    user_id integer NOT NULL,
    title character varying(120) NOT NULL,
    body character varying(400),
    is_read boolean DEFAULT false NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    target_role character varying(20),
    category character varying(30) DEFAULT 'info'::character varying NOT NULL,
    parcel_tracking_id character varying(24)
);


--
-- Name: notifications_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.notifications ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.notifications_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: office_tracking_counters; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.office_tracking_counters (
    office_id integer NOT NULL,
    last_number bigint DEFAULT 0 NOT NULL,
    CONSTRAINT office_tracking_counters_last_number_check CHECK ((last_number >= 0))
);


--
-- Name: offices; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.offices (
    id integer NOT NULL,
    code character varying(20) NOT NULL,
    name character varying(100) NOT NULL,
    address character varying(300),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    phone character varying(30) DEFAULT '+91 98421 00000'::character varying NOT NULL,
    email character varying(320) DEFAULT 'branch@perammanparcel.in'::character varying NOT NULL,
    city character varying(80) DEFAULT 'Sivakasi'::character varying NOT NULL,
    pincode character varying(12) DEFAULT '626123'::character varying NOT NULL,
    operating_hours character varying(60) DEFAULT '08:00 AM – 09:00 PM'::character varying NOT NULL,
    CONSTRAINT offices_code_check CHECK (((code)::text ~ '^[A-Z0-9_]{2,20}$'::text)),
    CONSTRAINT offices_name_check CHECK ((btrim((name)::text) <> ''::text))
);


--
-- Name: offices_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.offices ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.offices_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: parcel_categories; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parcel_categories (
    id integer NOT NULL,
    name character varying(20) NOT NULL,
    max_length_cm numeric(7,2),
    max_width_cm numeric(7,2),
    max_height_cm numeric(7,2),
    max_weight_kg numeric(8,3),
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT parcel_categories_max_height_cm_check CHECK ((max_height_cm > (0)::numeric)),
    CONSTRAINT parcel_categories_max_length_cm_check CHECK ((max_length_cm > (0)::numeric)),
    CONSTRAINT parcel_categories_max_weight_kg_check CHECK ((max_weight_kg > (0)::numeric)),
    CONSTRAINT parcel_categories_max_width_cm_check CHECK ((max_width_cm > (0)::numeric)),
    CONSTRAINT parcel_categories_name_check CHECK ((btrim((name)::text) <> ''::text))
);


--
-- Name: parcel_categories_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.parcel_categories ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.parcel_categories_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: parcel_charge_corrections; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parcel_charge_corrections (
    id bigint NOT NULL,
    parcel_id bigint NOT NULL,
    old_charge numeric(10,2) NOT NULL,
    new_charge numeric(10,2) NOT NULL,
    reason character varying(300) NOT NULL,
    corrected_by integer NOT NULL,
    corrected_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT parcel_charge_corrections_check CHECK ((new_charge <> old_charge)),
    CONSTRAINT parcel_charge_corrections_new_charge_check CHECK ((new_charge >= (0)::numeric)),
    CONSTRAINT parcel_charge_corrections_old_charge_check CHECK ((old_charge >= (0)::numeric)),
    CONSTRAINT parcel_charge_corrections_reason_check CHECK ((btrim((reason)::text) <> ''::text))
);


--
-- Name: parcel_charge_corrections_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.parcel_charge_corrections ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.parcel_charge_corrections_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: parcel_status_history; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parcel_status_history (
    id bigint NOT NULL,
    parcel_id bigint NOT NULL,
    status_id integer NOT NULL,
    changed_by integer NOT NULL,
    location_text character varying(120),
    scanned_by_qr boolean DEFAULT false NOT NULL,
    remarks character varying(300),
    changed_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: TABLE parcel_status_history; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.parcel_status_history IS 'Every stage change with who and when. Never edited or deleted.';


--
-- Name: parcel_status_history_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.parcel_status_history ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.parcel_status_history_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: parcel_statuses; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parcel_statuses (
    id integer NOT NULL,
    code character varying(30) NOT NULL,
    label character varying(60) NOT NULL,
    sort_order integer DEFAULT 0 NOT NULL,
    is_final boolean DEFAULT false NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT parcel_statuses_code_check CHECK (((code)::text ~ '^[A-Z_]+$'::text))
);


--
-- Name: parcel_statuses_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.parcel_statuses ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.parcel_statuses_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: parcels; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.parcels (
    id bigint NOT NULL,
    tracking_id character varying(24) NOT NULL,
    qr_code uuid DEFAULT gen_random_uuid() NOT NULL,
    office_id integer NOT NULL,
    entry_type character varying(12) NOT NULL,
    destination_type character varying(4) NOT NULL,
    booked_by integer NOT NULL,
    crackers_shop_id integer,
    hub_id integer,
    receiver_id integer,
    product_type_id integer NOT NULL,
    category_id integer NOT NULL,
    pricing_config_id integer NOT NULL,
    rate_slab_id integer NOT NULL,
    current_status_id integer NOT NULL,
    assigned_collector_id integer,
    cancelled_by integer,
    sender_name character varying(100) NOT NULL,
    sender_phone character varying(16) NOT NULL,
    receiver_name character varying(100) NOT NULL,
    receiver_phone character varying(16) NOT NULL,
    delivery_address character varying(300),
    description character varying(300),
    quantity smallint DEFAULT 1 NOT NULL,
    length_cm numeric(7,2) NOT NULL,
    width_cm numeric(7,2) NOT NULL,
    height_cm numeric(7,2) NOT NULL,
    weight_kg numeric(8,3) NOT NULL,
    distance_km numeric(8,2) NOT NULL,
    chargeable_weight_kg numeric(8,3) NOT NULL,
    booked_charge numeric(10,2) NOT NULL,
    additional_charge numeric(10,2) DEFAULT 0 NOT NULL,
    price_breakdown jsonb NOT NULL,
    assigned_at timestamp with time zone,
    cancelled_at timestamp with time zone,
    cancel_reason character varying(200),
    booked_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT parcels_additional_charge_check CHECK ((additional_charge >= (0)::numeric)),
    CONSTRAINT parcels_booked_charge_check CHECK ((booked_charge >= (0)::numeric)),
    CONSTRAINT parcels_check CHECK (((assigned_collector_id IS NULL) = (assigned_at IS NULL))),
    CONSTRAINT parcels_check1 CHECK (((cancelled_at IS NULL) = (cancelled_by IS NULL))),
    CONSTRAINT parcels_check2 CHECK (((((destination_type)::text = 'HUB'::text) AND (hub_id IS NOT NULL)) OR (((destination_type)::text = 'HOME'::text) AND (hub_id IS NULL) AND (delivery_address IS NOT NULL)))),
    CONSTRAINT parcels_check3 CHECK ((((entry_type)::text = 'OFFICE_ENTRY'::text) OR (crackers_shop_id IS NOT NULL))),
    CONSTRAINT parcels_destination_type_check CHECK (((destination_type)::text = ANY (ARRAY[('HUB'::character varying)::text, ('HOME'::character varying)::text]))),
    CONSTRAINT parcels_distance_km_check CHECK ((distance_km >= (0)::numeric)),
    CONSTRAINT parcels_entry_type_check CHECK (((entry_type)::text = ANY (ARRAY[('OFFICE_ENTRY'::character varying)::text, ('SHOP_PICKUP'::character varying)::text]))),
    CONSTRAINT parcels_height_cm_check CHECK ((height_cm > (0)::numeric)),
    CONSTRAINT parcels_length_cm_check CHECK ((length_cm > (0)::numeric)),
    CONSTRAINT parcels_quantity_check CHECK ((quantity > 0)),
    CONSTRAINT parcels_receiver_name_check CHECK ((btrim((receiver_name)::text) <> ''::text)),
    CONSTRAINT parcels_receiver_phone_check CHECK (((receiver_phone)::text ~ '^\+91[6-9][0-9]{9}$'::text)),
    CONSTRAINT parcels_sender_name_check CHECK ((btrim((sender_name)::text) <> ''::text)),
    CONSTRAINT parcels_sender_phone_check CHECK (((sender_phone)::text ~ '^\+91[6-9][0-9]{9}$'::text)),
    CONSTRAINT parcels_weight_kg_check CHECK ((weight_kg > (0)::numeric)),
    CONSTRAINT parcels_width_cm_check CHECK ((width_cm > (0)::numeric))
);


--
-- Name: TABLE parcels; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.parcels IS 'Locked after booking, except stage, Collector and cancellation.';


--
-- Name: COLUMN parcels.destination_type; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.parcels.destination_type IS 'HUB = another district hub. HOME = Chennai door delivery by the Collector.';


--
-- Name: COLUMN parcels.distance_km; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.parcels.distance_km IS 'PENDING CLIENT: how distance is entered or derived.';


--
-- Name: COLUMN parcels.booked_charge; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.parcels.booked_charge IS 'Set by the database at booking. Later changes go to parcel_charge_corrections.';


--
-- Name: parcels_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.parcels ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.parcels_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: password_reset_otps; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.password_reset_otps (
    id bigint NOT NULL,
    user_id integer NOT NULL,
    channel character varying(5) NOT NULL,
    code_hash character(64) NOT NULL,
    attempts smallint DEFAULT 0 NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    used_at timestamp with time zone,
    CONSTRAINT password_reset_otps_attempts_check CHECK ((attempts >= 0)),
    CONSTRAINT password_reset_otps_channel_check CHECK (((channel)::text = ANY (ARRAY[('EMAIL'::character varying)::text, ('SMS'::character varying)::text]))),
    CONSTRAINT password_reset_otps_check CHECK ((expires_at > created_at)),
    CONSTRAINT password_reset_otps_code_hash_check CHECK ((code_hash ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: password_reset_otps_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.password_reset_otps ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.password_reset_otps_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.permissions (
    id integer NOT NULL,
    code character varying(60) NOT NULL,
    description character varying(200)
);


--
-- Name: permissions_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.permissions ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.permissions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: pricing_configs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.pricing_configs (
    id integer NOT NULL,
    name character varying(100) NOT NULL,
    effective_from date NOT NULL,
    effective_to date,
    volumetric_divisor numeric(8,2),
    rounding_mode character varying(7) DEFAULT 'NEAREST'::character varying NOT NULL,
    rounding_step numeric(6,2) DEFAULT 1 NOT NULL,
    created_by integer NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    collection_charge numeric(10,2) DEFAULT 30 NOT NULL,
    CONSTRAINT pricing_configs_check CHECK (((effective_to IS NULL) OR (effective_to >= effective_from))),
    CONSTRAINT pricing_configs_collection_charge_check CHECK ((collection_charge >= (0)::numeric)),
    CONSTRAINT pricing_configs_name_check CHECK ((btrim((name)::text) <> ''::text)),
    CONSTRAINT pricing_configs_rounding_mode_check CHECK (((rounding_mode)::text = ANY (ARRAY[('NEAREST'::character varying)::text, ('UP'::character varying)::text, ('DOWN'::character varying)::text]))),
    CONSTRAINT pricing_configs_rounding_step_check CHECK ((rounding_step > (0)::numeric)),
    CONSTRAINT pricing_configs_volumetric_divisor_check CHECK ((volumetric_divisor > (0)::numeric))
);


--
-- Name: pricing_configs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.pricing_configs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.pricing_configs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: product_types; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.product_types (
    id integer NOT NULL,
    name character varying(60) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    CONSTRAINT product_types_name_check CHECK ((btrim((name)::text) <> ''::text))
);


--
-- Name: product_types_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.product_types ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.product_types_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: rate_slabs; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.rate_slabs (
    id integer NOT NULL,
    pricing_config_id integer NOT NULL,
    category_id integer,
    min_distance_km numeric(8,2) DEFAULT 0 NOT NULL,
    max_distance_km numeric(8,2),
    min_weight_kg numeric(8,3) DEFAULT 0 NOT NULL,
    max_weight_kg numeric(8,3),
    base_charge numeric(10,2) DEFAULT 0 NOT NULL,
    per_kg numeric(10,4) DEFAULT 0 NOT NULL,
    per_km numeric(10,4) DEFAULT 0 NOT NULL,
    per_kg_km numeric(10,6) DEFAULT 0 NOT NULL,
    minimum_charge numeric(10,2) DEFAULT 0 NOT NULL,
    CONSTRAINT rate_slabs_base_charge_check CHECK ((base_charge >= (0)::numeric)),
    CONSTRAINT rate_slabs_check CHECK (((max_distance_km IS NULL) OR (max_distance_km > min_distance_km))),
    CONSTRAINT rate_slabs_check1 CHECK (((max_weight_kg IS NULL) OR (max_weight_kg > min_weight_kg))),
    CONSTRAINT rate_slabs_min_distance_km_check CHECK ((min_distance_km >= (0)::numeric)),
    CONSTRAINT rate_slabs_min_weight_kg_check CHECK ((min_weight_kg >= (0)::numeric)),
    CONSTRAINT rate_slabs_minimum_charge_check CHECK ((minimum_charge >= (0)::numeric)),
    CONSTRAINT rate_slabs_per_kg_check CHECK ((per_kg >= (0)::numeric)),
    CONSTRAINT rate_slabs_per_kg_km_check CHECK ((per_kg_km >= (0)::numeric)),
    CONSTRAINT rate_slabs_per_km_check CHECK ((per_km >= (0)::numeric))
);


--
-- Name: rate_slabs_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.rate_slabs ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.rate_slabs_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: receivers; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.receivers (
    id integer NOT NULL,
    full_name character varying(100) NOT NULL,
    phone character varying(16) NOT NULL,
    address character varying(300),
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    CONSTRAINT receivers_full_name_check CHECK ((btrim((full_name)::text) <> ''::text)),
    CONSTRAINT receivers_phone_check CHECK (((phone)::text ~ '^\+91[6-9][0-9]{9}$'::text))
);


--
-- Name: receivers_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.receivers ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.receivers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: refresh_tokens; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.refresh_tokens (
    id bigint NOT NULL,
    user_id integer NOT NULL,
    token_hash character(64) NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    expires_at timestamp with time zone NOT NULL,
    revoked_at timestamp with time zone,
    CONSTRAINT refresh_tokens_check CHECK ((expires_at > created_at)),
    CONSTRAINT refresh_tokens_token_hash_check CHECK ((token_hash ~ '^[0-9a-f]{64}$'::text))
);


--
-- Name: refresh_tokens_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.refresh_tokens ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.refresh_tokens_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: role_permissions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.role_permissions (
    role_id integer NOT NULL,
    permission_id integer NOT NULL
);


--
-- Name: roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.roles (
    id integer NOT NULL,
    name character varying(50) NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: roles_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.roles ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.roles_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: status_roles; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.status_roles (
    status_id integer NOT NULL,
    role_id integer NOT NULL
);


--
-- Name: status_transitions; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.status_transitions (
    from_status_id integer NOT NULL,
    to_status_id integer NOT NULL,
    applies_to character varying(4) DEFAULT 'ANY'::character varying NOT NULL,
    CONSTRAINT status_transitions_applies_to_check CHECK (((applies_to)::text = ANY (ARRAY[('ANY'::character varying)::text, ('HUB'::character varying)::text, ('HOME'::character varying)::text]))),
    CONSTRAINT status_transitions_check CHECK ((from_status_id <> to_status_id))
);


--
-- Name: TABLE status_transitions; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.status_transitions IS 'applies_to limits a move to HUB or HOME parcels.';


--
-- Name: system_settings; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.system_settings (
    setting_key character varying(60) NOT NULL,
    setting_value character varying(500) NOT NULL,
    updated_by integer,
    updated_at timestamp with time zone DEFAULT now() NOT NULL
);


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    id integer NOT NULL,
    role_id integer NOT NULL,
    office_id integer,
    manager_id integer,
    login_id character varying(40) NOT NULL,
    email character varying(320),
    phone character varying(16) NOT NULL,
    full_name character varying(100) NOT NULL,
    password_hash character varying(255) NOT NULL,
    access_scope character varying(6) DEFAULT 'OFFICE'::character varying NOT NULL,
    is_active boolean DEFAULT true NOT NULL,
    created_at timestamp with time zone DEFAULT now() NOT NULL,
    updated_at timestamp with time zone DEFAULT now() NOT NULL,
    assigned_shop_name character varying(120),
    last_login_at timestamp with time zone,
    CONSTRAINT users_access_scope_check CHECK (((access_scope)::text = ANY (ARRAY[('ALL'::character varying)::text, ('OFFICE'::character varying)::text]))),
    CONSTRAINT users_check CHECK (((manager_id IS NULL) OR (manager_id <> id))),
    CONSTRAINT users_email_check CHECK (((email IS NULL) OR ((email)::text ~ '^[^@\s]+@[^@\s]+\.[^@\s]+$'::text))),
    CONSTRAINT users_full_name_check CHECK ((btrim((full_name)::text) <> ''::text)),
    CONSTRAINT users_login_id_check CHECK (((login_id)::text ~ '^[A-Za-z0-9_.]{3,40}$'::text)),
    CONSTRAINT users_phone_check CHECK (((phone)::text ~ '^\+91[6-9][0-9]{9}$'::text))
);


--
-- Name: TABLE users; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON TABLE public.users IS 'One role per person. Deactivate, never delete: business rows reference users.';


--
-- Name: COLUMN users.manager_id; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.users.manager_id IS 'Collectors only: the Manager they are listed under.';


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

ALTER TABLE public.users ALTER COLUMN id ADD GENERATED ALWAYS AS IDENTITY (
    SEQUENCE NAME public.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1
);


--
-- Name: v_parcel_charges; Type: VIEW; Schema: public; Owner: -
--

CREATE VIEW public.v_parcel_charges AS
 SELECT id AS parcel_id,
    tracking_id,
    booked_charge,
    COALESCE(( SELECT c.new_charge
           FROM public.parcel_charge_corrections c
          WHERE (c.parcel_id = p.id)
          ORDER BY c.id DESC
         LIMIT 1), booked_charge) AS current_charge
   FROM public.parcels p;


--
-- Name: audit_log audit_log_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_log
    ADD CONSTRAINT audit_log_pkey PRIMARY KEY (id);


--
-- Name: collection_records collection_records_parcel_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_records
    ADD CONSTRAINT collection_records_parcel_id_key UNIQUE (parcel_id);


--
-- Name: collection_records collection_records_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_records
    ADD CONSTRAINT collection_records_pkey PRIMARY KEY (id);


--
-- Name: crackers_shops crackers_shops_office_id_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crackers_shops
    ADD CONSTRAINT crackers_shops_office_id_name_key UNIQUE (office_id, name);


--
-- Name: crackers_shops crackers_shops_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crackers_shops
    ADD CONSTRAINT crackers_shops_pkey PRIMARY KEY (id);


--
-- Name: crackers_shops crackers_shops_shop_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crackers_shops
    ADD CONSTRAINT crackers_shops_shop_code_key UNIQUE (shop_code);


--
-- Name: device_tokens device_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_tokens
    ADD CONSTRAINT device_tokens_pkey PRIMARY KEY (id);


--
-- Name: device_tokens device_tokens_push_token_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_tokens
    ADD CONSTRAINT device_tokens_push_token_key UNIQUE (push_token);


--
-- Name: hubs hubs_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hubs
    ADD CONSTRAINT hubs_name_key UNIQUE (name);


--
-- Name: hubs hubs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.hubs
    ADD CONSTRAINT hubs_pkey PRIMARY KEY (id);


--
-- Name: message_templates message_templates_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.message_templates
    ADD CONSTRAINT message_templates_name_key UNIQUE (name);


--
-- Name: message_templates message_templates_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.message_templates
    ADD CONSTRAINT message_templates_pkey PRIMARY KEY (id);


--
-- Name: notification_logs notification_logs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_logs
    ADD CONSTRAINT notification_logs_pkey PRIMARY KEY (id);


--
-- Name: notifications notifications_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_pkey PRIMARY KEY (id);


--
-- Name: office_tracking_counters office_tracking_counters_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.office_tracking_counters
    ADD CONSTRAINT office_tracking_counters_pkey PRIMARY KEY (office_id);


--
-- Name: offices offices_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offices
    ADD CONSTRAINT offices_code_key UNIQUE (code);


--
-- Name: offices offices_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.offices
    ADD CONSTRAINT offices_pkey PRIMARY KEY (id);


--
-- Name: parcel_categories parcel_categories_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_categories
    ADD CONSTRAINT parcel_categories_name_key UNIQUE (name);


--
-- Name: parcel_categories parcel_categories_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_categories
    ADD CONSTRAINT parcel_categories_pkey PRIMARY KEY (id);


--
-- Name: parcel_charge_corrections parcel_charge_corrections_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_charge_corrections
    ADD CONSTRAINT parcel_charge_corrections_pkey PRIMARY KEY (id);


--
-- Name: parcel_status_history parcel_status_history_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_status_history
    ADD CONSTRAINT parcel_status_history_pkey PRIMARY KEY (id);


--
-- Name: parcel_statuses parcel_statuses_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_statuses
    ADD CONSTRAINT parcel_statuses_code_key UNIQUE (code);


--
-- Name: parcel_statuses parcel_statuses_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_statuses
    ADD CONSTRAINT parcel_statuses_pkey PRIMARY KEY (id);


--
-- Name: parcels parcels_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_pkey PRIMARY KEY (id);


--
-- Name: parcels parcels_qr_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_qr_code_key UNIQUE (qr_code);


--
-- Name: parcels parcels_tracking_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_tracking_id_key UNIQUE (tracking_id);


--
-- Name: password_reset_otps password_reset_otps_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_reset_otps
    ADD CONSTRAINT password_reset_otps_pkey PRIMARY KEY (id);


--
-- Name: permissions permissions_code_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_code_key UNIQUE (code);


--
-- Name: permissions permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.permissions
    ADD CONSTRAINT permissions_pkey PRIMARY KEY (id);


--
-- Name: pricing_configs pricing_configs_daterange_excl; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pricing_configs
    ADD CONSTRAINT pricing_configs_daterange_excl EXCLUDE USING gist (daterange(effective_from, effective_to, '[]'::text) WITH &&);


--
-- Name: pricing_configs pricing_configs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pricing_configs
    ADD CONSTRAINT pricing_configs_pkey PRIMARY KEY (id);


--
-- Name: product_types product_types_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_types
    ADD CONSTRAINT product_types_name_key UNIQUE (name);


--
-- Name: product_types product_types_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.product_types
    ADD CONSTRAINT product_types_pkey PRIMARY KEY (id);


--
-- Name: rate_slabs rate_slabs_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rate_slabs
    ADD CONSTRAINT rate_slabs_pkey PRIMARY KEY (id);


--
-- Name: rate_slabs rate_slabs_pricing_config_id_coalesce_numrange_numrange1_excl; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rate_slabs
    ADD CONSTRAINT rate_slabs_pricing_config_id_coalesce_numrange_numrange1_excl EXCLUDE USING gist (pricing_config_id WITH =, COALESCE(category_id, 0) WITH =, numrange(min_distance_km, max_distance_km, '[)'::text) WITH &&, numrange(min_weight_kg, max_weight_kg, '[)'::text) WITH &&);


--
-- Name: receivers receivers_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.receivers
    ADD CONSTRAINT receivers_pkey PRIMARY KEY (id);


--
-- Name: refresh_tokens refresh_tokens_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_pkey PRIMARY KEY (id);


--
-- Name: refresh_tokens refresh_tokens_token_hash_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_token_hash_key UNIQUE (token_hash);


--
-- Name: role_permissions role_permissions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_pkey PRIMARY KEY (role_id, permission_id);


--
-- Name: roles roles_name_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_name_key UNIQUE (name);


--
-- Name: roles roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.roles
    ADD CONSTRAINT roles_pkey PRIMARY KEY (id);


--
-- Name: status_roles status_roles_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_roles
    ADD CONSTRAINT status_roles_pkey PRIMARY KEY (status_id, role_id);


--
-- Name: status_transitions status_transitions_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT status_transitions_pkey PRIMARY KEY (from_status_id, to_status_id);


--
-- Name: system_settings system_settings_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_pkey PRIMARY KEY (setting_key);


--
-- Name: users users_email_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_email_key UNIQUE (email);


--
-- Name: users users_login_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_login_id_key UNIQUE (login_id);


--
-- Name: users users_phone_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_phone_key UNIQUE (phone);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: audit_log_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_log_created_at_idx ON public.audit_log USING btree (created_at DESC);


--
-- Name: audit_log_table_name_record_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_log_table_name_record_id_idx ON public.audit_log USING btree (table_name, record_id);


--
-- Name: audit_log_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX audit_log_user_id_idx ON public.audit_log USING btree (user_id);


--
-- Name: collection_records_collected_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX collection_records_collected_by_idx ON public.collection_records USING btree (collected_by);


--
-- Name: collection_records_crackers_shop_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX collection_records_crackers_shop_id_idx ON public.collection_records USING btree (crackers_shop_id);


--
-- Name: crackers_shops_manager_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX crackers_shops_manager_id_idx ON public.crackers_shops USING btree (manager_id);


--
-- Name: crackers_shops_office_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX crackers_shops_office_id_idx ON public.crackers_shops USING btree (office_id);


--
-- Name: device_tokens_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX device_tokens_user_id_idx ON public.device_tokens USING btree (user_id);


--
-- Name: message_templates_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX message_templates_status_id_idx ON public.message_templates USING btree (status_id);


--
-- Name: notification_logs_parcel_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notification_logs_parcel_id_idx ON public.notification_logs USING btree (parcel_id);


--
-- Name: notification_logs_template_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notification_logs_template_id_idx ON public.notification_logs USING btree (template_id);


--
-- Name: notification_logs_triggered_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notification_logs_triggered_by_idx ON public.notification_logs USING btree (triggered_by);


--
-- Name: notifications_user_id_is_read_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX notifications_user_id_is_read_idx ON public.notifications USING btree (user_id, is_read);


--
-- Name: parcel_charge_corrections_corrected_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcel_charge_corrections_corrected_by_idx ON public.parcel_charge_corrections USING btree (corrected_by);


--
-- Name: parcel_charge_corrections_parcel_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcel_charge_corrections_parcel_id_idx ON public.parcel_charge_corrections USING btree (parcel_id);


--
-- Name: parcel_status_history_changed_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcel_status_history_changed_by_idx ON public.parcel_status_history USING btree (changed_by);


--
-- Name: parcel_status_history_parcel_id_changed_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcel_status_history_parcel_id_changed_at_idx ON public.parcel_status_history USING btree (parcel_id, changed_at);


--
-- Name: parcel_status_history_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcel_status_history_status_id_idx ON public.parcel_status_history USING btree (status_id);


--
-- Name: parcels_assigned_collector_id_current_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_assigned_collector_id_current_status_id_idx ON public.parcels USING btree (assigned_collector_id, current_status_id);


--
-- Name: parcels_booked_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_booked_by_idx ON public.parcels USING btree (booked_by);


--
-- Name: parcels_cancelled_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_cancelled_by_idx ON public.parcels USING btree (cancelled_by);


--
-- Name: parcels_category_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_category_id_idx ON public.parcels USING btree (category_id);


--
-- Name: parcels_crackers_shop_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_crackers_shop_id_idx ON public.parcels USING btree (crackers_shop_id);


--
-- Name: parcels_current_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_current_status_id_idx ON public.parcels USING btree (current_status_id);


--
-- Name: parcels_hub_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_hub_id_idx ON public.parcels USING btree (hub_id);


--
-- Name: parcels_office_id_booked_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_office_id_booked_at_idx ON public.parcels USING btree (office_id, booked_at DESC);


--
-- Name: parcels_office_id_current_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_office_id_current_status_id_idx ON public.parcels USING btree (office_id, current_status_id);


--
-- Name: parcels_pricing_config_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_pricing_config_id_idx ON public.parcels USING btree (pricing_config_id);


--
-- Name: parcels_product_type_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_product_type_id_idx ON public.parcels USING btree (product_type_id);


--
-- Name: parcels_rate_slab_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_rate_slab_id_idx ON public.parcels USING btree (rate_slab_id);


--
-- Name: parcels_receiver_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_receiver_id_idx ON public.parcels USING btree (receiver_id);


--
-- Name: parcels_receiver_phone_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_receiver_phone_idx ON public.parcels USING btree (receiver_phone);


--
-- Name: parcels_sender_phone_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX parcels_sender_phone_idx ON public.parcels USING btree (sender_phone);


--
-- Name: password_reset_otps_user_id_created_at_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX password_reset_otps_user_id_created_at_idx ON public.password_reset_otps USING btree (user_id, created_at DESC);


--
-- Name: pricing_configs_created_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX pricing_configs_created_by_idx ON public.pricing_configs USING btree (created_by);


--
-- Name: rate_slabs_category_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rate_slabs_category_id_idx ON public.rate_slabs USING btree (category_id);


--
-- Name: rate_slabs_pricing_config_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX rate_slabs_pricing_config_id_idx ON public.rate_slabs USING btree (pricing_config_id);


--
-- Name: receivers_phone_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX receivers_phone_idx ON public.receivers USING btree (phone);


--
-- Name: refresh_tokens_user_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX refresh_tokens_user_id_idx ON public.refresh_tokens USING btree (user_id);


--
-- Name: role_permissions_permission_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX role_permissions_permission_id_idx ON public.role_permissions USING btree (permission_id);


--
-- Name: status_roles_role_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX status_roles_role_id_idx ON public.status_roles USING btree (role_id);


--
-- Name: status_transitions_to_status_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX status_transitions_to_status_id_idx ON public.status_transitions USING btree (to_status_id);


--
-- Name: system_settings_updated_by_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX system_settings_updated_by_idx ON public.system_settings USING btree (updated_by);


--
-- Name: users_manager_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX users_manager_id_idx ON public.users USING btree (manager_id);


--
-- Name: users_office_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX users_office_id_idx ON public.users USING btree (office_id);


--
-- Name: users_role_id_idx; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX users_role_id_idx ON public.users USING btree (role_id);


--
-- Name: crackers_shops audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.crackers_shops FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: hubs audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.hubs FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: message_templates audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.message_templates FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: offices audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.offices FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: parcel_categories audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.parcel_categories FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: parcel_charge_corrections audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT ON public.parcel_charge_corrections FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: parcel_statuses audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.parcel_statuses FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: pricing_configs audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.pricing_configs FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: product_types audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.product_types FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: rate_slabs audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.rate_slabs FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: receivers audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.receivers FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: roles audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.roles FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: status_roles audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.status_roles FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: status_transitions audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.status_transitions FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: system_settings audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.system_settings FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: users audit; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER audit AFTER INSERT OR DELETE OR UPDATE ON public.users FOR EACH ROW EXECUTE FUNCTION public.audit_row();


--
-- Name: collection_records collections_bi; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER collections_bi BEFORE INSERT ON public.collection_records FOR EACH ROW EXECUTE FUNCTION public.collection_check();


--
-- Name: parcel_charge_corrections correct_nochange; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER correct_nochange BEFORE DELETE OR UPDATE ON public.parcel_charge_corrections FOR EACH ROW EXECUTE FUNCTION public.forbid_change();


--
-- Name: parcel_charge_corrections corrections_bi; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER corrections_bi BEFORE INSERT ON public.parcel_charge_corrections FOR EACH ROW EXECUTE FUNCTION public.corrections_before_insert();


--
-- Name: parcel_status_history history_nochange; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER history_nochange BEFORE DELETE OR UPDATE ON public.parcel_status_history FOR EACH ROW EXECUTE FUNCTION public.forbid_change();


--
-- Name: notification_logs notif_bi; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notif_bi BEFORE INSERT ON public.notification_logs FOR EACH ROW EXECUTE FUNCTION public.notification_before_insert();


--
-- Name: notification_logs notif_nochange; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER notif_nochange BEFORE DELETE OR UPDATE ON public.notification_logs FOR EACH ROW EXECUTE FUNCTION public.forbid_change();


--
-- Name: offices offices_ai; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER offices_ai AFTER INSERT ON public.offices FOR EACH ROW EXECUTE FUNCTION public.offices_after_insert();


--
-- Name: parcels parcels_ai; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER parcels_ai AFTER INSERT ON public.parcels FOR EACH ROW EXECUTE FUNCTION public.parcels_after_insert();


--
-- Name: parcels parcels_au; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER parcels_au AFTER UPDATE ON public.parcels FOR EACH ROW EXECUTE FUNCTION public.parcels_after_update();


--
-- Name: parcels parcels_bi; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER parcels_bi BEFORE INSERT ON public.parcels FOR EACH ROW EXECUTE FUNCTION public.parcels_before_insert();


--
-- Name: parcels parcels_bu; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER parcels_bu BEFORE UPDATE ON public.parcels FOR EACH ROW EXECUTE FUNCTION public.parcels_before_update();


--
-- Name: parcels parcels_nodelete; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER parcels_nodelete BEFORE DELETE ON public.parcels FOR EACH ROW EXECUTE FUNCTION public.forbid_change();


--
-- Name: crackers_shops shops_bw; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER shops_bw BEFORE INSERT OR UPDATE ON public.crackers_shops FOR EACH ROW EXECUTE FUNCTION public.shops_check();


--
-- Name: parcel_categories t_admin_categories; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_categories BEFORE INSERT OR DELETE OR UPDATE ON public.parcel_categories FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: hubs t_admin_hubs; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_hubs BEFORE INSERT OR DELETE OR UPDATE ON public.hubs FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: offices t_admin_offices; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_offices BEFORE INSERT OR DELETE OR UPDATE ON public.offices FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: pricing_configs t_admin_pricing; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_pricing BEFORE INSERT OR DELETE OR UPDATE ON public.pricing_configs FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: product_types t_admin_products; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_products BEFORE INSERT OR DELETE OR UPDATE ON public.product_types FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: receivers t_admin_receivers; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_receivers BEFORE INSERT OR DELETE OR UPDATE ON public.receivers FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: roles t_admin_roles; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_roles BEFORE INSERT OR DELETE OR UPDATE ON public.roles FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: system_settings t_admin_settings; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_settings BEFORE INSERT OR DELETE OR UPDATE ON public.system_settings FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: rate_slabs t_admin_slabs; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_slabs BEFORE INSERT OR DELETE OR UPDATE ON public.rate_slabs FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: status_roles t_admin_sroles; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_sroles BEFORE INSERT OR DELETE OR UPDATE ON public.status_roles FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: parcel_statuses t_admin_statuses; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_statuses BEFORE INSERT OR DELETE OR UPDATE ON public.parcel_statuses FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: message_templates t_admin_templates; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_templates BEFORE INSERT OR DELETE OR UPDATE ON public.message_templates FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: status_transitions t_admin_transitions; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_admin_transitions BEFORE INSERT OR DELETE OR UPDATE ON public.status_transitions FOR EACH ROW EXECUTE FUNCTION public.admin_only();


--
-- Name: hubs t_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_upd BEFORE UPDATE ON public.hubs FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: offices t_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_upd BEFORE UPDATE ON public.offices FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: receivers t_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_upd BEFORE UPDATE ON public.receivers FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: system_settings t_upd; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER t_upd BEFORE UPDATE ON public.system_settings FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();


--
-- Name: users users_bw; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER users_bw BEFORE INSERT OR UPDATE ON public.users FOR EACH ROW EXECUTE FUNCTION public.users_before_write();


--
-- Name: audit_log audit_log_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.audit_log
    ADD CONSTRAINT audit_log_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: collection_records collection_records_collected_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_records
    ADD CONSTRAINT collection_records_collected_by_fkey FOREIGN KEY (collected_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: collection_records collection_records_crackers_shop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_records
    ADD CONSTRAINT collection_records_crackers_shop_id_fkey FOREIGN KEY (crackers_shop_id) REFERENCES public.crackers_shops(id) ON DELETE RESTRICT;


--
-- Name: collection_records collection_records_parcel_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.collection_records
    ADD CONSTRAINT collection_records_parcel_id_fkey FOREIGN KEY (parcel_id) REFERENCES public.parcels(id) ON DELETE RESTRICT;


--
-- Name: crackers_shops crackers_shops_manager_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crackers_shops
    ADD CONSTRAINT crackers_shops_manager_id_fkey FOREIGN KEY (manager_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: crackers_shops crackers_shops_office_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.crackers_shops
    ADD CONSTRAINT crackers_shops_office_id_fkey FOREIGN KEY (office_id) REFERENCES public.offices(id) ON DELETE RESTRICT;


--
-- Name: device_tokens device_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.device_tokens
    ADD CONSTRAINT device_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: message_templates message_templates_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.message_templates
    ADD CONSTRAINT message_templates_status_id_fkey FOREIGN KEY (status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: notification_logs notification_logs_parcel_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_logs
    ADD CONSTRAINT notification_logs_parcel_id_fkey FOREIGN KEY (parcel_id) REFERENCES public.parcels(id) ON DELETE RESTRICT;


--
-- Name: notification_logs notification_logs_template_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_logs
    ADD CONSTRAINT notification_logs_template_id_fkey FOREIGN KEY (template_id) REFERENCES public.message_templates(id) ON DELETE RESTRICT;


--
-- Name: notification_logs notification_logs_triggered_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notification_logs
    ADD CONSTRAINT notification_logs_triggered_by_fkey FOREIGN KEY (triggered_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: notifications notifications_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.notifications
    ADD CONSTRAINT notifications_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: office_tracking_counters office_tracking_counters_office_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.office_tracking_counters
    ADD CONSTRAINT office_tracking_counters_office_id_fkey FOREIGN KEY (office_id) REFERENCES public.offices(id) ON DELETE RESTRICT;


--
-- Name: parcel_charge_corrections parcel_charge_corrections_corrected_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_charge_corrections
    ADD CONSTRAINT parcel_charge_corrections_corrected_by_fkey FOREIGN KEY (corrected_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: parcel_charge_corrections parcel_charge_corrections_parcel_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_charge_corrections
    ADD CONSTRAINT parcel_charge_corrections_parcel_id_fkey FOREIGN KEY (parcel_id) REFERENCES public.parcels(id) ON DELETE RESTRICT;


--
-- Name: parcel_status_history parcel_status_history_changed_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_status_history
    ADD CONSTRAINT parcel_status_history_changed_by_fkey FOREIGN KEY (changed_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: parcel_status_history parcel_status_history_parcel_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_status_history
    ADD CONSTRAINT parcel_status_history_parcel_id_fkey FOREIGN KEY (parcel_id) REFERENCES public.parcels(id) ON DELETE RESTRICT;


--
-- Name: parcel_status_history parcel_status_history_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcel_status_history
    ADD CONSTRAINT parcel_status_history_status_id_fkey FOREIGN KEY (status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_assigned_collector_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_assigned_collector_id_fkey FOREIGN KEY (assigned_collector_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_booked_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_booked_by_fkey FOREIGN KEY (booked_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_cancelled_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_cancelled_by_fkey FOREIGN KEY (cancelled_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.parcel_categories(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_crackers_shop_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_crackers_shop_id_fkey FOREIGN KEY (crackers_shop_id) REFERENCES public.crackers_shops(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_current_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_current_status_id_fkey FOREIGN KEY (current_status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_hub_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_hub_id_fkey FOREIGN KEY (hub_id) REFERENCES public.hubs(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_office_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_office_id_fkey FOREIGN KEY (office_id) REFERENCES public.offices(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_pricing_config_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_pricing_config_id_fkey FOREIGN KEY (pricing_config_id) REFERENCES public.pricing_configs(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_product_type_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_product_type_id_fkey FOREIGN KEY (product_type_id) REFERENCES public.product_types(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_rate_slab_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_rate_slab_id_fkey FOREIGN KEY (rate_slab_id) REFERENCES public.rate_slabs(id) ON DELETE RESTRICT;


--
-- Name: parcels parcels_receiver_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.parcels
    ADD CONSTRAINT parcels_receiver_id_fkey FOREIGN KEY (receiver_id) REFERENCES public.receivers(id) ON DELETE RESTRICT;


--
-- Name: password_reset_otps password_reset_otps_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.password_reset_otps
    ADD CONSTRAINT password_reset_otps_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: pricing_configs pricing_configs_created_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.pricing_configs
    ADD CONSTRAINT pricing_configs_created_by_fkey FOREIGN KEY (created_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: rate_slabs rate_slabs_category_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rate_slabs
    ADD CONSTRAINT rate_slabs_category_id_fkey FOREIGN KEY (category_id) REFERENCES public.parcel_categories(id) ON DELETE RESTRICT;


--
-- Name: rate_slabs rate_slabs_pricing_config_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.rate_slabs
    ADD CONSTRAINT rate_slabs_pricing_config_id_fkey FOREIGN KEY (pricing_config_id) REFERENCES public.pricing_configs(id) ON DELETE RESTRICT;


--
-- Name: refresh_tokens refresh_tokens_user_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.refresh_tokens
    ADD CONSTRAINT refresh_tokens_user_id_fkey FOREIGN KEY (user_id) REFERENCES public.users(id) ON DELETE CASCADE;


--
-- Name: role_permissions role_permissions_permission_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_permission_id_fkey FOREIGN KEY (permission_id) REFERENCES public.permissions(id) ON DELETE CASCADE;


--
-- Name: role_permissions role_permissions_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.role_permissions
    ADD CONSTRAINT role_permissions_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE CASCADE;


--
-- Name: status_roles status_roles_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_roles
    ADD CONSTRAINT status_roles_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE RESTRICT;


--
-- Name: status_roles status_roles_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_roles
    ADD CONSTRAINT status_roles_status_id_fkey FOREIGN KEY (status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: status_transitions status_transitions_from_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT status_transitions_from_status_id_fkey FOREIGN KEY (from_status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: status_transitions status_transitions_to_status_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.status_transitions
    ADD CONSTRAINT status_transitions_to_status_id_fkey FOREIGN KEY (to_status_id) REFERENCES public.parcel_statuses(id) ON DELETE RESTRICT;


--
-- Name: system_settings system_settings_updated_by_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.system_settings
    ADD CONSTRAINT system_settings_updated_by_fkey FOREIGN KEY (updated_by) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: users users_manager_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_manager_id_fkey FOREIGN KEY (manager_id) REFERENCES public.users(id) ON DELETE RESTRICT;


--
-- Name: users users_office_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_office_id_fkey FOREIGN KEY (office_id) REFERENCES public.offices(id) ON DELETE RESTRICT;


--
-- Name: users users_role_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_role_id_fkey FOREIGN KEY (role_id) REFERENCES public.roles(id) ON DELETE RESTRICT;


--
-- Name: parcel_bills; Type: TABLE; Schema: public; Owner: -
--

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

CREATE TRIGGER t_bills_updated_at
    BEFORE UPDATE ON public.parcel_bills
    FOR EACH ROW EXECUTE FUNCTION public.set_updated_at();

CREATE TRIGGER t_audit_parcel_bills
    AFTER INSERT OR UPDATE OR DELETE ON public.parcel_bills
    FOR EACH ROW EXECUTE FUNCTION public.audit_row();

-- End of schema definition


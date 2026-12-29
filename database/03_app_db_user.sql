-- 03_app_db_user.sql
-- Provision least-privilege PostgreSQL login role (parcel_app) for the FastAPI backend.
--
-- Usage:
--   psql -d parcel_db -v ON_ERROR_STOP=1 -v app_pw='<strong_password>' -f 03_app_db_user.sql

\if :{?app_pw}
\else
  \echo 'Missing required parameter: -v app_pw=...'
  \quit 1
\endif

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'parcel_app') THEN
    CREATE ROLE parcel_app LOGIN;
  END IF;
END
$$;

ALTER ROLE parcel_app PASSWORD :'app_pw';

GRANT USAGE ON SCHEMA public TO parcel_app;
GRANT SELECT, INSERT, UPDATE, DELETE ON ALL TABLES IN SCHEMA public TO parcel_app;
GRANT USAGE, SELECT ON ALL SEQUENCES IN SCHEMA public TO parcel_app;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO parcel_app;

ALTER DEFAULT PRIVILEGES IN SCHEMA public
  GRANT SELECT, INSERT, UPDATE ON TABLES TO parcel_app;
ALTER DEFAULT PRIVILEGES IN SCHEMA public
  GRANT USAGE, SELECT ON SEQUENCES TO parcel_app;

-- Restrict hard deletes to ephemeral session/notification tables only
REVOKE DELETE ON ALL TABLES IN SCHEMA public FROM parcel_app;
GRANT DELETE ON public.refresh_tokens, public.device_tokens, public.notifications, public.password_reset_otps TO parcel_app;

-- Keep audit_log and tracking counters trigger-managed
REVOKE UPDATE, DELETE ON public.audit_log FROM parcel_app;
REVOKE INSERT ON public.office_tracking_counters FROM parcel_app;

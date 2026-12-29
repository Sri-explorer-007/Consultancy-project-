-- 04_health_check.sql
-- Post-install schema verification queries.

\pset tuples_only on

\echo '--- Base tables (expected: 29)'
SELECT COUNT(*)
  FROM information_schema.tables
 WHERE table_schema = 'public'
   AND table_type = 'BASE TABLE';

\echo '--- Active offices'
SELECT string_agg(code, ', ' ORDER BY code)
  FROM public.offices;

\echo '--- System roles'
SELECT string_agg(name, ', ' ORDER BY id)
  FROM public.roles;

\echo '--- Parcel status workflow'
SELECT string_agg(code, ' > ' ORDER BY sort_order)
  FROM public.parcel_statuses;

\echo '--- Admin accounts (expected: >= 1)'
SELECT COUNT(*)
  FROM public.users u
  JOIN public.roles r ON r.id = u.role_id
 WHERE r.name = 'ADMIN';

\echo '--- Master data counts (pricing_configs, hubs, crackers_shops)'
SELECT
  (SELECT COUNT(*) FROM public.pricing_configs) AS pricing_configs,
  (SELECT COUNT(*) FROM public.hubs)            AS hubs,
  (SELECT COUNT(*) FROM public.crackers_shops)  AS crackers_shops;

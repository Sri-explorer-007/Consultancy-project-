-- 02_first_admin.sql
-- Seed the initial ADMIN account using a pre-hashed bcrypt password.
--
-- Usage:
--   psql -d parcel_db -v ON_ERROR_STOP=1 \
--        -v login_id='admin' -v phone='+919XXXXXXXXX' \
--        -v full_name='Admin' -v pw_hash='<bcrypt_hash>' -f 02_first_admin.sql

\if :{?login_id}
\else
  \echo 'Missing required parameter: -v login_id=...'
  \quit 1
\endif
\if :{?phone}
\else
  \echo 'Missing required parameter: -v phone=+91...'
  \quit 1
\endif
\if :{?full_name}
\else
  \echo 'Missing required parameter: -v full_name=...'
  \quit 1
\endif
\if :{?pw_hash}
\else
  \echo 'Missing required parameter: -v pw_hash=... (generate with make_password_hash.py)'
  \quit 1
\endif

INSERT INTO public.users (role_id, login_id, phone, full_name, password_hash)
SELECT r.id, :'login_id', :'phone', :'full_name', :'pw_hash'
  FROM public.roles r
 WHERE r.name = 'ADMIN';

SELECT id, login_id, full_name
  FROM public.users
 WHERE login_id = :'login_id';

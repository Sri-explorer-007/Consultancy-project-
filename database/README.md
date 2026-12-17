# Peramman Parcel Service Database

Run on an empty PostgreSQL 16 database in the following order:

1. `./install.sh` (loads `01_schema.sql` and runs `04_health_check.sql`)
2. `python make_password_hash.py`, then run `02_first_admin.sql` (creates the initial Admin user)
3. `03_app_db_user.sql` (creates the application database user)
4. Use `backup.sh` and `restore.sh` for regular backups and restores.

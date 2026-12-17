# Database Scripts

Scripts for setting up and maintaining the PostgreSQL 16 database.

1. Run `./install.sh` on a fresh database to load `01_schema.sql` and verify it with `04_health_check.sql`.
2. Generate an admin password hash with `python make_password_hash.py` and run `02_first_admin.sql`.
3. Run `03_app_db_user.sql` to create the application database user.
4. Use `backup.sh` and `restore.sh` when taking or restoring `pg_dump` backups.

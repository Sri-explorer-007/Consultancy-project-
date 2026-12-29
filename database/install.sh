#!/usr/bin/env bash
# Provision a new PostgreSQL 16 database and load the schema.
# Usage:
#   ADMIN_URL=postgresql://postgres@localhost/postgres ./install.sh parcel_db
set -euo pipefail

db_name="${1:?Usage: $0 <database_name>}"
: "${ADMIN_URL:?Set ADMIN_URL before running this script}"

if [[ ! "$db_name" =~ ^[a-zA-Z_][a-zA-Z0-9_-]*$ ]]; then
  echo "Invalid database name: $db_name" >&2
  exit 1
fi

psql "$ADMIN_URL" -v ON_ERROR_STOP=1 -v dbname="$db_name" \
  -c "SELECT format('CREATE DATABASE %I', :'dbname') \gexec"

url_no_query="${ADMIN_URL%%\?*}"
url_query=""
if [[ "$ADMIN_URL" == *\?* ]]; then
  url_query="?${ADMIN_URL#*\?}"
fi
target_url="${url_no_query%/*}/${db_name}${url_query}"

psql "$target_url" -v ON_ERROR_STOP=1 -f 01_schema.sql
psql "$target_url" -v ON_ERROR_STOP=1 -f 05_parcel_bills.sql
psql "$target_url" -f 04_health_check.sql

#!/usr/bin/env bash
# Grant LOGIN + password to piggies_bi_ro on misc-core (see provision_piggies_bi_ro.sql).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")" && pwd)"
HOST="${PIGGIES_PG_HOST:-172.16.20.10}"
DB="${PIGGIES_PG_DB:-piggies}"
USER="${PIGGIES_PG_ADMIN_USER:-postgres}"

if [[ -z "${PIGGIES_BI_RO_PASSWORD:-}" ]]; then
  echo "Set PIGGIES_BI_RO_PASSWORD (URL-safe; also used in PIGGIES_BI_RO_DB_URI on VM 235)." >&2
  exit 1
fi

psql -h "$HOST" -U "$USER" -d "$DB" -v ON_ERROR_STOP=1 \
  -v bi_ro_password="$PIGGIES_BI_RO_PASSWORD" \
  -f "$ROOT/provision_piggies_bi_ro.sql"

echo "OK: piggies_bi_ro can LOGIN on ${HOST}/${DB}"
echo "Set on VM 235 .env:"
echo "  PIGGIES_BI_RO_DB_URI=postgresql+psycopg2://piggies_bi_ro:…@${HOST}:5432/${DB}"

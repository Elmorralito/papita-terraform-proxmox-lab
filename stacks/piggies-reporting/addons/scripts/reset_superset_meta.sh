#!/usr/bin/env bash
# Drop and recreate empty superset_meta on misc-core (CT 230) after a failed first init.
# Requires SSH to a PVE node that can pct exec 230 (default pve-001).
set -euo pipefail

PVE_HOST="${PVE_HOST:-172.16.0.101}"
CTID="${MISC_CORE_CTID:-230}"

ssh -o BatchMode=yes "root@${PVE_HOST}" pct exec "${CTID}" -- \
  psql -U postgres -v ON_ERROR_STOP=1 <<'SQL'
SELECT pg_terminate_backend(pid)
FROM pg_stat_activity
WHERE datname = 'superset_meta' AND pid <> pg_backend_pid();

DROP DATABASE IF EXISTS superset_meta;
CREATE DATABASE superset_meta OWNER superset_meta;
GRANT ALL PRIVILEGES ON DATABASE superset_meta TO superset_meta;
SQL

echo "OK: superset_meta recreated empty (owner=superset_meta)."

-- Provision LOGIN for Alembic role piggies_bi_ro (created NOSUPERUSER without LOGIN in 0104).
-- Run against misc-core Postgres database `piggies` as a superuser / owner.
--
--   export PIGGIES_BI_RO_PASSWORD='…'   # URL-safe; same value as PIGGIES_BI_RO_DB_URI password
--   psql -h 172.16.20.10 -U postgres -d piggies -v ON_ERROR_STOP=1 \
--     -v bi_ro_password="$PIGGIES_BI_RO_PASSWORD" -f provision_piggies_bi_ro.sql
--
-- Idempotent: safe to re-run after password rotation.

DO $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM pg_roles WHERE rolname = 'piggies_bi_ro') THEN
    RAISE EXCEPTION 'role piggies_bi_ro missing — apply Alembic revision 0104_bi_superset_views_and_ai_snapshots first';
  END IF;
END
$$;

ALTER ROLE piggies_bi_ro WITH LOGIN PASSWORD :'bi_ro_password';

GRANT USAGE ON SCHEMA public TO piggies_bi_ro;
GRANT SELECT ON
  v_bi_effective_place_settings,
  v_bi_ledger_priced_movements,
  v_bi_stock_cover,
  v_bi_rebalance_candidates,
  v_bi_lot_expiry,
  v_bi_purchasing_monthly,
  v_bi_waste_summary,
  v_bi_ai_assessments
TO piggies_bi_ro;

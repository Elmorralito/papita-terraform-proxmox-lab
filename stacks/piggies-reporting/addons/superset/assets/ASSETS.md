# Superset assets

| File                            | Role                                                                                 |
| ------------------------------- | ------------------------------------------------------------------------------------ |
| `dashboards_catalog.yaml`       | Source of truth for dashboard/dataset UUIDs (must match Piggies `DASHBOARD_UUIDS_*`) |
| `piggies_dashboards_bundle.zip` | **Required for `superset-init` import** — not committed; build on a running Superset |

## UUID lockstep

From `addons/`:

```bash
python3 scripts/check_dashboard_uuids.py \
  /path/to/Piggies-VetPharma-Track/modules/backend/src/piggies_vetpharma_track/application/use_cases/insights_superset_embed.py
```

## Bootstrap UUID lockstep (no charts yet)

After compose is healthy, create DB + datasets + empty embeddable dashboards:

```bash
# from stacks/piggies-reporting/addons on a machine that can SSH to VM 235
docker cp scripts/bootstrap_superset_assets.py superset-app:/app/scripts/
docker exec superset-app python /app/scripts/bootstrap_superset_assets.py
```

This upserts catalog UUIDs and enables Embedded SDK allow-domains. Insights Guest JWT
minting can succeed; canvases stay blank until charts exist in the zip below.

## Build `piggies_dashboards_bundle.zip`

Charts cannot be invented from the catalog alone. On a configured Superset (admin UI or CLI):

1. Create the database connection from `PIGGIES_BI_RO_DB_URI` with UUID `c0a8140c-0000-4000-8000-000000000000` (or run bootstrap above).
2. Register datasets listed in the catalog (same UUIDs).
3. Build each dashboard (cost + qty-only) using the catalog UUIDs / panels.
4. Export:

```bash
# inside the superset-app container
superset export-dashboards -f /tmp/piggies_dashboards_bundle.zip
# copy to this directory as piggies_dashboards_bundle.zip
```

5. Re-run `docker compose up` so `superset-init` imports the zip when present.

Until the zip exists, `superset-init` still upgrades/init admin; Insights stays on native React reports (Guest JWT mint may succeed but empty dashboards).

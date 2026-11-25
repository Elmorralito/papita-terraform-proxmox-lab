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

`bootstrap_superset_assets.py` forces `EmbeddedDashboard.uuid == Dashboard.uuid` so
`@superset-ui/embedded-sdk` `id` and Guest JWT `resources[].id` stay on the catalog UUIDs.

## Bootstrap + seed charts

After compose is healthy, on VM 235 (`debian@172.16.20.12`, `/opt/piggies-reporting`):

```bash
docker cp scripts/bootstrap_superset_assets.py superset-app:/app/scripts/
docker exec superset-app python /app/scripts/bootstrap_superset_assets.py

docker cp scripts/seed_superset_charts.py superset-app:/app/scripts/
docker exec superset-app python /app/scripts/seed_superset_charts.py
```

Bootstrap upserts DB + datasets + embeddable dashboards. Seed attaches deterministic
charts (tables / pies / bars / big numbers) to all 16 cost + qty-only dashboards.

## Build `piggies_dashboards_bundle.zip`

After seed (or after hand-tuning in the admin UI):

```bash
docker exec superset-app /app/.venv/bin/superset export-dashboards -f /tmp/piggies_dashboards_bundle.zip
docker cp superset-app:/tmp/piggies_dashboards_bundle.zip \
  /opt/piggies-reporting/superset/assets/piggies_dashboards_bundle.zip
```

Re-run `docker compose up` so `superset-init` imports the zip when present.
Do **not** commit the zip; regenerate via seed + export.

#!/usr/bin/env bash
# Stage catalog + ASSETS for handoff; does not fabricate a Superset export zip.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
ASSETS="$ROOT/superset/assets"
OUT="${1:-$ROOT/superset/assets/staging}"

mkdir -p "$OUT"
cp -f "$ASSETS/dashboards_catalog.yaml" "$OUT/"
cp -f "$ASSETS/ASSETS.md" "$OUT/"
if [[ -f "$ASSETS/piggies_dashboards_bundle.zip" ]]; then
  cp -f "$ASSETS/piggies_dashboards_bundle.zip" "$OUT/"
  echo "Included existing piggies_dashboards_bundle.zip"
else
  echo "NOTE: piggies_dashboards_bundle.zip missing — see ASSETS.md to export from Superset"
fi

# addons -> piggies-reporting -> stacks -> papita-tf -> papita-projects -> Projects
EMBED_DEFAULT="$(cd "$ROOT/../../../../.." 2>/dev/null && pwd)/AgroRB/Piggies-VetPharma-Track/modules/backend/src/piggies_vetpharma_track/application/use_cases/insights_superset_embed.py"
if [[ -f "${PIGGIES_EMBED_PY:-$EMBED_DEFAULT}" ]]; then
  python3 "$ROOT/scripts/check_dashboard_uuids.py" "${PIGGIES_EMBED_PY:-$EMBED_DEFAULT}" || true
fi

echo "Staged → $OUT"

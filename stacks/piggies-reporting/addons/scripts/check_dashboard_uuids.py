#!/usr/bin/env python3
"""Fail if dashboards_catalog.yaml UUIDs drift from Piggies DASHBOARD_UUIDS_* maps."""

from __future__ import annotations

import re
import sys
from pathlib import Path

try:
    import yaml
except ImportError:  # pragma: no cover
    print("PyYAML required: pip install pyyaml", file=sys.stderr)
    sys.exit(2)

ROOT = Path(__file__).resolve().parents[1]
CATALOG = ROOT / "superset" / "assets" / "dashboards_catalog.yaml"

# Default path when repos share …/Projects/{papita-projects,AgroRB}/…
DEFAULT_EMBED = (
    Path(__file__).resolve().parents[6]
    / "AgroRB"
    / "Piggies-VetPharma-Track"
    / "modules"
    / "backend"
    / "src"
    / "piggies_vetpharma_track"
    / "application"
    / "use_cases"
    / "insights_superset_embed.py"
)


def _parse_python_maps(path: Path) -> dict[str, dict[str, str]]:
    text = path.read_text(encoding="utf-8")
    cost: dict[str, str] = {}
    qty: dict[str, str] = {}
    section = None
    for line in text.splitlines():
        if "DASHBOARD_UUIDS_COST" in line and "=" in line:
            section = "cost"
            continue
        if "DASHBOARD_UUIDS_QTY_ONLY" in line and "=" in line:
            section = "qty"
            continue
        if section and line.strip().startswith("}"):
            section = None
            continue
        m = re.match(r'\s*"([^"]+)":\s*"([^"]+)"', line)
        if not m or section is None:
            continue
        (cost if section == "cost" else qty)[m.group(1)] = m.group(2)
    return {"cost": cost, "qty": qty}


def main() -> int:
    embed_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_EMBED
    if not embed_path.is_file():
        print(f"missing embed maps: {embed_path}", file=sys.stderr)
        print("Pass path to insights_superset_embed.py as argv[1].", file=sys.stderr)
        return 1
    if not CATALOG.is_file():
        print(f"missing catalog: {CATALOG}", file=sys.stderr)
        return 1

    maps = _parse_python_maps(embed_path)
    catalog = yaml.safe_load(CATALOG.read_text(encoding="utf-8"))
    errors: list[str] = []
    kind_by_slug = {
        "piggies-panel": "panel",
        "piggies-overview": "overview",
        "piggies-purchasing": "purchasing",
        "piggies-monthly": "monthly",
        "piggies-stock": "stock",
        "piggies-waste": "waste",
        "piggies-expiry": "expiry",
        "piggies-balance": "balance",
    }
    for dash in catalog.get("dashboards") or []:
        slug = dash["slug"]
        kind = kind_by_slug.get(slug)
        if not kind:
            errors.append(f"unknown slug {slug}")
            continue
        if maps["cost"].get(kind) != dash.get("uuid_cost"):
            errors.append(f"{kind} cost UUID mismatch catalog={dash.get('uuid_cost')} code={maps['cost'].get(kind)}")
        if maps["qty"].get(kind) != dash.get("uuid_qty_only"):
            errors.append(f"{kind} qty UUID mismatch catalog={dash.get('uuid_qty_only')} code={maps['qty'].get(kind)}")

    if errors:
        print("UUID lockstep FAILED:", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1
    print(f"OK: {len(kind_by_slug)} dashboard UUID pairs match {embed_path.name}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

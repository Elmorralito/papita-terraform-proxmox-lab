#!/usr/bin/env python3
"""
Idempotent Superset metadata bootstrap for Piggies VetPharma Track.

Creates/updates the lockstep Database, SqlaTable datasets, Dashboard rows (cost + qty-only),
and embedded configs so Guest JWT embed can resolve deterministic UUIDs.

Run inside superset-app (Flask app context available via create_app):

  docker exec -i superset-app python /app/scripts/bootstrap_superset_assets.py

Catalog defaults to /app/superset_assets/dashboards_catalog.yaml (compose volume).
Requires PIGGIES_BI_RO_DB_URI and standard Superset env from addons/.env.
"""

from __future__ import annotations

import json
import os
import sys
import traceback
from dataclasses import dataclass, field
from typing import Any
from uuid import UUID

try:
    import yaml
except ImportError:  # pragma: no cover
    print("PyYAML required", file=sys.stderr)
    sys.exit(2)

DEFAULT_CATALOG = os.environ.get(
    "SUPERSET_ASSETS_CATALOG", "/app/superset_assets/dashboards_catalog.yaml"
)
DEFAULT_ALLOWED_DOMAINS = [
    "http://piggies.lab.papita",
    "https://piggies.agroinversionesrbsas.com",
    "http://localhost:3000",
]


@dataclass
class BootstrapReport:
    database_created: int = 0
    database_updated: int = 0
    datasets_created: int = 0
    datasets_updated: int = 0
    datasets_metadata_ok: int = 0
    datasets_metadata_errors: list[str] = field(default_factory=list)
    dashboards_created: int = 0
    dashboards_updated: int = 0
    embedded_created: int = 0
    embedded_updated: int = 0
    errors: list[str] = field(default_factory=list)


def _parse_uuid(value: str) -> UUID:
    return UUID(str(value))


def _load_catalog(path: str) -> dict[str, Any]:
    with open(path, encoding="utf-8") as fh:
        return yaml.safe_load(fh)


def _get_or_create_database(db_session, Database, spec: dict[str, Any], uri: str, report: BootstrapReport):
    uid = _parse_uuid(spec["uuid"])
    name = spec["database_name"]
    row = db_session.query(Database).filter(Database.uuid == uid).one_or_none()
    if row is None:
        row = db_session.query(Database).filter(Database.database_name == name).one_or_none()

    created = row is None
    if created:
        row = Database(database_name=name, uuid=uid)
        db_session.add(row)
        report.database_created += 1
    else:
        report.database_updated += 1

    row.uuid = uid
    row.database_name = name
    row.verbose_name = name
    row.set_sqlalchemy_uri(uri)
    row.expose_in_sqllab = bool(spec.get("expose_in_sqllab", False))
    row.allow_run_async = bool(spec.get("allow_run_async", True))
    row.allow_ctas = bool(spec.get("allow_ctas", False))
    row.allow_cvas = bool(spec.get("allow_cvas", False))
    row.allow_dml = bool(spec.get("allow_dml", False))
    row.allow_file_upload = False
    if not getattr(row, "configuration_method", None):
        row.configuration_method = "sqlalchemy_form"
    db_session.flush()
    return row


def _upsert_dataset(
    db_session,
    SqlaTable,
    *,
    database_id: int,
    table_name: str,
    dataset_uuid: UUID,
    description: str | None,
    report: BootstrapReport,
) -> SqlaTable:
    row = (
        db_session.query(SqlaTable)
        .filter(SqlaTable.uuid == dataset_uuid)
        .one_or_none()
    )
    if row is None:
        row = (
            db_session.query(SqlaTable)
            .filter(
                SqlaTable.database_id == database_id,
                SqlaTable.schema == "public",
                SqlaTable.table_name == table_name,
            )
            .one_or_none()
        )

    created = row is None
    if created:
        row = SqlaTable(
            table_name=table_name,
            schema="public",
            database_id=database_id,
            uuid=dataset_uuid,
        )
        db_session.add(row)
        report.datasets_created += 1
    else:
        report.datasets_updated += 1

    row.uuid = dataset_uuid
    row.table_name = table_name
    row.schema = "public"
    row.database_id = database_id
    if description:
        row.description = description
    db_session.flush()

    try:
        row.fetch_metadata()
        cols = len(getattr(row, "columns", []) or [])
        report.datasets_metadata_ok += 1
        if cols == 0:
            report.datasets_metadata_errors.append(f"{table_name}: zero columns after fetch")
    except Exception as exc:  # noqa: BLE001 — surface per-table connection errors
        report.datasets_metadata_errors.append(f"{table_name}: {exc!s}")

    return row


def _upsert_dashboard(
    db_session,
    Dashboard,
    EmbeddedDashboardDAO,
    *,
    dash_uuid: UUID,
    title: str,
    slug: str,
    allowed_domains: list[str],
    report: BootstrapReport,
) -> None:
    row = db_session.query(Dashboard).filter(Dashboard.uuid == dash_uuid).one_or_none()
    if row is None:
        row = db_session.query(Dashboard).filter(Dashboard.slug == slug).one_or_none()

    created = row is None
    if created:
        row = Dashboard(uuid=dash_uuid, dashboard_title=title, slug=slug)
        db_session.add(row)
        report.dashboards_created += 1
    else:
        report.dashboards_updated += 1

    row.uuid = dash_uuid
    row.dashboard_title = title
    row.slug = slug
    row.position_json = row.position_json or "{}"
    row.json_metadata = row.json_metadata or json.dumps({"color_scheme": ""})
    row.published = True
    db_session.flush()

    had_embedded = bool(row.embedded)
    embedded = EmbeddedDashboardDAO.upsert(row, allowed_domains)
    # Lockstep: Embedded SDK `id` and Guest JWT resource id both use catalog
    # dashboard UUIDs (see Piggies DASHBOARD_UUIDS_*). Superset otherwise mints
    # a random embedded.uuid → /bi/embedded/{catalog-uuid} 404s.
    embedded.uuid = dash_uuid
    db_session.flush()
    if had_embedded:
        report.embedded_updated += 1
    else:
        report.embedded_created += 1


def bootstrap(*, catalog_path: str = DEFAULT_CATALOG, allowed_domains: list[str] | None = None) -> BootstrapReport:
    from superset.app import create_app

    allowed = allowed_domains or DEFAULT_ALLOWED_DOMAINS
    catalog = _load_catalog(catalog_path)
    uri_env = catalog["database"].get("sqlalchemy_uri_env", "PIGGIES_BI_RO_DB_URI")
    uri = os.environ.get(uri_env, "").strip()
    if not uri:
        raise RuntimeError(f"Missing env var {uri_env}")

    report = BootstrapReport()
    app = create_app()

    with app.app_context():
        from superset.connectors.sqla.models import SqlaTable
        from superset.daos.dashboard import EmbeddedDashboardDAO
        from superset.extensions import db
        from superset.models.core import Database
        from superset.models.dashboard import Dashboard

        try:
            database = _get_or_create_database(
                db.session, Database, catalog["database"], uri, report
            )

            for ds in catalog.get("datasets") or []:
                _upsert_dataset(
                    db.session,
                    SqlaTable,
                    database_id=database.id,
                    table_name=ds["table_name"],
                    dataset_uuid=_parse_uuid(ds["uuid"]),
                    description=ds.get("description"),
                    report=report,
                )

            for dash in catalog.get("dashboards") or []:
                title = dash["title"]
                base_slug = dash["slug"]
                for variant, key in (("cost", "uuid_cost"), ("qty", "uuid_qty_only")):
                    dash_uuid = _parse_uuid(dash[key])
                    slug = base_slug if variant == "cost" else f"{base_slug}-qty"
                    _upsert_dashboard(
                        db.session,
                        Dashboard,
                        EmbeddedDashboardDAO,
                        dash_uuid=dash_uuid,
                        title=title,
                        slug=slug,
                        allowed_domains=allowed,
                        report=report,
                    )

            db.session.commit()
        except Exception as exc:  # noqa: BLE001
            db.session.rollback()
            report.errors.append(f"rollback: {exc!s}")
            report.errors.append(traceback.format_exc())

    return report


def _print_report(report: BootstrapReport) -> int:
    print("=== bootstrap_superset_assets ===")
    print(
        f"database: created={report.database_created} updated={report.database_updated}"
    )
    print(
        f"datasets: created={report.datasets_created} updated={report.datasets_updated} "
        f"metadata_ok={report.datasets_metadata_ok}"
    )
    print(
        f"dashboards: created={report.dashboards_created} updated={report.dashboards_updated}"
    )
    print(
        f"embedded: created={report.embedded_created} updated={report.embedded_updated}"
    )
    if report.datasets_metadata_errors:
        print("dataset metadata warnings:")
        for line in report.datasets_metadata_errors:
            print(f"  - {line}")
    if report.errors:
        print("errors:", file=sys.stderr)
        for line in report.errors:
            print(f"  - {line}", file=sys.stderr)
        return 1
    return 0


def main() -> int:
    catalog = sys.argv[1] if len(sys.argv) > 1 else DEFAULT_CATALOG
    if not os.path.isfile(catalog):
        print(f"catalog not found: {catalog}", file=sys.stderr)
        return 2
    return _print_report(bootstrap(catalog_path=catalog))


if __name__ == "__main__":
    raise SystemExit(main())

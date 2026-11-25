#!/usr/bin/env python3
"""
Seed minimal Superset charts onto lockstep dashboards (cost + qty-only).

Idempotent: chart UUIDs are deterministic (c0a8140c-0020-… / 0120-…).
Empty bootstrap dashboards get a first useful canvas so Insights embed is not blank.

Run inside superset-app:

  docker exec -i superset-app python /app/scripts/seed_superset_charts.py
"""

from __future__ import annotations

import json
import sys
import traceback
from dataclasses import dataclass, field
from typing import Any
from uuid import UUID

DATASET = {
    "settings": UUID("c0a8140c-0010-4000-8000-000000000000"),
    "ledger": UUID("c0a8140c-0010-4000-8000-000000000001"),
    "stock": UUID("c0a8140c-0010-4000-8000-000000000002"),
    "rebalance": UUID("c0a8140c-0010-4000-8000-000000000003"),
    "expiry": UUID("c0a8140c-0010-4000-8000-000000000004"),
    "purchasing": UUID("c0a8140c-0010-4000-8000-000000000005"),
    "ai": UUID("c0a8140c-0010-4000-8000-000000000006"),
    "waste": UUID("c0a8140c-0010-4000-8000-000000000007"),
}

# Dashboard UUID → chart UUID stubs (nibble 0x0020 cost / 0x0120 qty).
DASH_COST = {
    "panel": UUID("c0a8140c-0001-4000-8000-000000000001"),
    "overview": UUID("c0a8140c-0002-4000-8000-000000000002"),
    "purchasing": UUID("c0a8140c-0003-4000-8000-000000000003"),
    "monthly": UUID("c0a8140c-0004-4000-8000-000000000004"),
    "stock": UUID("c0a8140c-0005-4000-8000-000000000005"),
    "waste": UUID("c0a8140c-0006-4000-8000-000000000006"),
    "expiry": UUID("c0a8140c-0007-4000-8000-000000000007"),
    "balance": UUID("c0a8140c-0008-4000-8000-000000000008"),
}
DASH_QTY = {
    "panel": UUID("c0a8140c-0001-4000-8000-000000000101"),
    "overview": UUID("c0a8140c-0002-4000-8000-000000000102"),
    "purchasing": UUID("c0a8140c-0003-4000-8000-000000000103"),
    "monthly": UUID("c0a8140c-0004-4000-8000-000000000104"),
    "stock": UUID("c0a8140c-0005-4000-8000-000000000105"),
    "waste": UUID("c0a8140c-0006-4000-8000-000000000106"),
    "expiry": UUID("c0a8140c-0007-4000-8000-000000000107"),
    "balance": UUID("c0a8140c-0008-4000-8000-000000000108"),
}


@dataclass
class SeedReport:
    charts_created: int = 0
    charts_updated: int = 0
    dashboards_layouted: int = 0
    errors: list[str] = field(default_factory=list)


def _metric(col: str, label: str | None = None) -> dict[str, Any]:
    return {
        "expressionType": "SIMPLE",
        "column": {"column_name": col},
        "aggregate": "SUM",
        "label": label or f"SUM({col})",
        "optionName": f"metric_{col}",
    }


def _count_metric(col: str = "tenant_id", label: str = "COUNT") -> dict[str, Any]:
    return {
        "expressionType": "SIMPLE",
        "column": {"column_name": col},
        "aggregate": "COUNT",
        "label": label,
        "optionName": f"metric_count_{col}",
    }


def _groupby(col: str) -> dict[str, Any]:
    return {"column_name": col}


def _table_params(ds_id: int, columns: list[str], *, row_limit: int = 200) -> dict[str, Any]:
    return {
        "datasource": f"{ds_id}__table",
        "viz_type": "table",
        "query_mode": "raw",
        "all_columns": columns,
        "percent_metrics": [],
        "adhoc_filters": [],
        "row_limit": row_limit,
        "server_pagination": True,
        "server_page_length": 25,
        "include_search": True,
        "show_cell_bars": True,
    }


def _bar_params(
    ds_id: int, *, x: str, metric_col: str, metric_label: str, row_limit: int = 50
) -> dict[str, Any]:
    return {
        "datasource": f"{ds_id}__table",
        "viz_type": "echarts_timeseries_bar",
        "x_axis": x,
        "metrics": [_metric(metric_col, metric_label)],
        "groupby": [],
        "adhoc_filters": [],
        "row_limit": row_limit,
        "orientation": "vertical",
        "rich_tooltip": True,
        "show_legend": False,
        "y_axis_format": ",.2f",
    }


def _pie_params(ds_id: int, *, dim: str, metric_col: str, metric_label: str) -> dict[str, Any]:
    return {
        "datasource": f"{ds_id}__table",
        "viz_type": "pie",
        "groupby": [_groupby(dim)],
        "metric": _metric(metric_col, metric_label),
        "adhoc_filters": [],
        "row_limit": 25,
        "show_legend": True,
        "label_type": "key_value_percent",
        "number_format": ",.2f",
    }


def _big_number_params(ds_id: int, metric_col: str, metric_label: str) -> dict[str, Any]:
    return {
        "datasource": f"{ds_id}__table",
        "viz_type": "big_number_total",
        "metric": _metric(metric_col, metric_label),
        "adhoc_filters": [],
        "subheader": metric_label,
        "y_axis_format": ",.2f",
    }


def _cover_scatter_table(ds_id: int, *, value_col: str) -> dict[str, Any]:
    """Cover/value canvas as a searchable table (stable vs fragile bubble params)."""
    return _table_params(
        ds_id,
        [
            "cover_status",
            "site_code",
            "barn_code",
            "item_code",
            "item_name",
            "cover_days",
            "min_days",
            "max_days",
            "on_hand_qty",
            value_col,
            "daily_demand",
        ],
    )


def _chart_uuid(kind: str, index: int, *, qty: bool) -> UUID:
    # c0a8140c-0020-4000-8000-KKIIIIIIIIII  (KK=dashboard ordinal, II=chart index)
    # qty uses 0120 namespace.
    kind_ord = {
        "panel": 1,
        "overview": 2,
        "purchasing": 3,
        "monthly": 4,
        "stock": 5,
        "waste": 6,
        "expiry": 7,
        "balance": 8,
    }[kind]
    base = 0x0120 if qty else 0x0020
    # last 12 hex: kind(2) + index(10) → keep unique within namespace
    tail = (kind_ord << 40) | index
    return UUID(f"c0a8140c-{base:04x}-4000-8000-{tail:012x}")


def _upsert_slice(
    db_session,
    Slice,
    *,
    uid: UUID,
    name: str,
    ds_id: int,
    viz_type: str,
    params: dict[str, Any],
    report: SeedReport,
):
    row = db_session.query(Slice).filter(Slice.uuid == uid).one_or_none()
    created = row is None
    if created:
        row = Slice(uuid=uid)
        db_session.add(row)
        report.charts_created += 1
    else:
        report.charts_updated += 1

    row.uuid = uid
    row.slice_name = name
    row.datasource_type = "table"
    row.datasource_id = ds_id
    row.viz_type = viz_type
    row.params = json.dumps(params)
    db_session.flush()
    return row


def _layout(title: str, slices: list[Any]) -> str:
    """Build a simple v2 dashboard layout: one chart per full-width row."""
    pos: dict[str, Any] = {
        "DASHBOARD_VERSION_KEY": "v2",
        "ROOT_ID": {"type": "ROOT", "id": "ROOT_ID", "children": ["GRID_ID"]},
        "GRID_ID": {
            "type": "GRID",
            "id": "GRID_ID",
            "children": [],
            "parents": ["ROOT_ID"],
        },
        "HEADER_ID": {"type": "HEADER", "id": "HEADER_ID", "meta": {"text": title}},
    }
    grid_children: list[str] = []
    for i, sl in enumerate(slices):
        row_id = f"ROW-{i}"
        chart_key = f"CHART-{sl.id}"
        grid_children.append(row_id)
        pos[row_id] = {
            "type": "ROW",
            "id": row_id,
            "children": [chart_key],
            "parents": ["ROOT_ID", "GRID_ID"],
            "meta": {"background": "BACKGROUND_TRANSPARENT"},
        }
        pos[chart_key] = {
            "type": "CHART",
            "id": chart_key,
            "children": [],
            "parents": ["ROOT_ID", "GRID_ID", row_id],
            "meta": {
                "width": 12,
                "height": 48 if i == 0 else 56,
                "chartId": sl.id,
                "uuid": str(sl.uuid),
                "sliceName": sl.slice_name,
            },
        }
    pos["GRID_ID"]["children"] = grid_children
    return json.dumps(pos)


def _specs_for(kind: str, *, qty: bool, ds_ids: dict[str, int]) -> list[dict[str, Any]]:
    """Return ordered chart specs for a dashboard kind."""
    money = not qty
    stock_id = ds_ids["stock"]
    ledger_id = ds_ids["ledger"]
    purch_id = ds_ids["purchasing"]
    waste_id = ds_ids["waste"]
    expiry_id = ds_ids["expiry"]
    rebal_id = ds_ids["rebalance"]
    ai_id = ds_ids["ai"]
    settings_id = ds_ids["settings"]

    stock_value_col = "inventory_value" if money else "on_hand_qty"
    stock_value_label = "Inventory value" if money else "On-hand qty"
    spend_col = "purchased_amount" if money else "purchased_quantity"
    spend_label = "Purchased amount" if money else "Purchased qty"
    waste_col = "waste_amount" if money else "waste_quantity"
    waste_label = "Waste amount" if money else "Waste qty"
    mov_col = "reporting_movement_value" if money else "abs_quantity"
    mov_label = "Movement value" if money else "Abs quantity"
    lot_val = "lot_value" if money else "on_hand_qty"

    if kind == "panel":
        return [
            {
                "index": 1,
                "name": "Cover status triage table",
                "viz": "table",
                "params": _table_params(
                    stock_id,
                    [
                        "cover_status",
                        "site_code",
                        "barn_code",
                        "item_code",
                        "item_name",
                        "on_hand_qty",
                        "cover_days",
                        "min_days",
                        "max_days",
                        stock_value_col,
                    ],
                ),
            },
            {
                "index": 2,
                "name": "Cover status counts",
                "viz": "pie",
                "params": {
                    "datasource": f"{stock_id}__table",
                    "viz_type": "pie",
                    "groupby": [_groupby("cover_status")],
                    "metric": _count_metric("item_id", "SKUs"),
                    "adhoc_filters": [],
                    "row_limit": 20,
                    "show_legend": True,
                    "label_type": "key_value_percent",
                },
            },
        ]

    if kind == "overview":
        return [
            {
                "index": 1,
                "name": "AI assessment scorecard",
                "viz": "table",
                "params": _table_params(
                    ai_id,
                    [
                        "evaluated_at",
                        "kind",
                        "overall_health",
                        "ensemble_risk_score",
                        "primary_bottleneck",
                        "recommended_disposition",
                        "consensus_status",
                        "degraded",
                    ],
                    row_limit=50,
                ),
            },
            {
                "index": 2,
                "name": f"KPI · {stock_value_label}",
                "viz": "big_number_total",
                "params": _big_number_params(stock_id, stock_value_col, stock_value_label),
            },
            {
                "index": 3,
                "name": f"Monthly purchases ({spend_label})",
                "viz": "echarts_timeseries_bar",
                "params": _bar_params(
                    purch_id, x="year_month", metric_col=spend_col, metric_label=spend_label
                ),
            },
            {
                "index": 4,
                "name": "Ledger movements by type",
                "viz": "pie",
                "params": _pie_params(
                    ledger_id, dim="movement_type", metric_col=mov_col, metric_label=mov_label
                ),
            },
        ]

    if kind == "purchasing":
        return [
            {
                "index": 1,
                "name": f"Spend by supplier ({spend_label})",
                "viz": "pie",
                "params": _pie_params(
                    purch_id, dim="supplier_name", metric_col=spend_col, metric_label=spend_label
                ),
            },
            {
                "index": 2,
                "name": "Purchase detail",
                "viz": "table",
                "params": _table_params(
                    purch_id,
                    [
                        "year_month",
                        "site_code",
                        "supplier_name",
                        "item_code",
                        "item_name",
                        "receipt_lines",
                        "purchased_quantity",
                        "avg_unit_cost" if money else "quantity_uom",
                        spend_col if money else "purchased_quantity",
                    ],
                ),
            },
        ]

    if kind == "monthly":
        return [
            {
                "index": 1,
                "name": f"Monthly spend by item class ({spend_label})",
                "viz": "echarts_timeseries_bar",
                "params": {
                    **_bar_params(
                        purch_id, x="year_month", metric_col=spend_col, metric_label=spend_label
                    ),
                    "groupby": ["item_class"],
                    "show_legend": True,
                    "stack": "Yes",
                },
            },
            {
                "index": 2,
                "name": "Product × month matrix",
                "viz": "table",
                "params": _table_params(
                    purch_id,
                    [
                        "item_code",
                        "item_name",
                        "item_class",
                        "year_month",
                        "purchased_quantity",
                        "receipt_lines",
                        spend_col if money else "purchased_quantity",
                    ],
                ),
            },
        ]

    if kind == "stock":
        return [
            {
                "index": 1,
                "name": "Days-of-cover detail",
                "viz": "table",
                "params": _cover_scatter_table(stock_id, value_col=stock_value_col),
            },
            {
                "index": 2,
                "name": "Rebalance candidates",
                "viz": "table",
                "params": _table_params(
                    rebal_id,
                    [
                        "item_code",
                        "item_name",
                        "source_site_code",
                        "source_cover_days",
                        "source_on_hand_qty",
                        "destination_site_code",
                        "destination_status",
                        "destination_cover_days",
                        "destination_on_hand_qty",
                    ],
                ),
            },
        ]

    if kind == "waste":
        return [
            {
                "index": 1,
                "name": f"KPI · {waste_label}",
                "viz": "big_number_total",
                "params": _big_number_params(waste_id, waste_col, waste_label),
            },
            {
                "index": 2,
                "name": "Waste by reason",
                "viz": "pie",
                "params": _pie_params(
                    waste_id, dim="reason_code", metric_col=waste_col, metric_label=waste_label
                ),
            },
            {
                "index": 3,
                "name": "Waste detail",
                "viz": "table",
                "params": _table_params(
                    waste_id,
                    [
                        "local_month",
                        "site_code",
                        "barn_code",
                        "item_code",
                        "reason_code",
                        "waste_movements",
                        "waste_quantity",
                        waste_col if money else "waste_quantity",
                        "consumed_quantity",
                    ],
                ),
            },
        ]

    if kind == "expiry":
        return [
            {
                "index": 1,
                "name": "Lot expiry risk table",
                "viz": "table",
                "params": _table_params(
                    expiry_id,
                    [
                        "lot_status",
                        "fefo_expiry_at_risk",
                        "days_left",
                        "days_to_consume_lot",
                        "site_code",
                        "item_code",
                        "lot_code",
                        "on_hand_qty",
                        lot_val,
                        "expiry_date",
                    ],
                ),
            },
            {
                "index": 2,
                "name": "Expiring lots by status",
                "viz": "pie",
                "params": {
                    "datasource": f"{expiry_id}__table",
                    "viz_type": "pie",
                    "groupby": [_groupby("lot_status")],
                    "metric": _count_metric("lot_id", "Lots"),
                    "adhoc_filters": [],
                    "row_limit": 20,
                    "show_legend": True,
                    "label_type": "key_value_percent",
                },
            },
        ]

    if kind == "balance":
        return [
            {
                "index": 1,
                "name": f"Movements over time ({mov_label})",
                "viz": "echarts_timeseries_bar",
                "params": {
                    **_bar_params(
                        ledger_id, x="local_date", metric_col=mov_col, metric_label=mov_label
                    ),
                    "groupby": ["movement_type"],
                    "show_legend": True,
                    "stack": "Yes",
                    "row_limit": 500,
                },
            },
            {
                "index": 2,
                "name": "Cover threshold provenance",
                "viz": "table",
                "params": _table_params(
                    settings_id,
                    [
                        "tenant_id",
                        "site_id",
                        "item_id",
                        "item_class",
                        "cover_min_days",
                        "cover_max_days",
                        "cover_trailing_days",
                        "waste_rate_target_pct",
                    ],
                ),
            },
            {
                "index": 3,
                "name": "Band alert stock rows",
                "viz": "table",
                "params": _table_params(
                    stock_id,
                    [
                        "cover_status",
                        "site_code",
                        "barn_code",
                        "item_code",
                        "cover_days",
                        "min_days",
                        "max_days",
                        "on_hand_qty",
                        stock_value_col,
                    ],
                ),
            },
        ]

    raise KeyError(kind)


def seed() -> SeedReport:
    from superset.app import create_app

    report = SeedReport()
    app = create_app()

    with app.app_context():
        from superset.connectors.sqla.models import SqlaTable
        from superset.extensions import db
        from superset.models.dashboard import Dashboard
        from superset.models.slice import Slice

        try:
            ds_ids: dict[str, int] = {}
            for key, uid in DATASET.items():
                row = db.session.query(SqlaTable).filter(SqlaTable.uuid == uid).one_or_none()
                if row is None:
                    raise RuntimeError(f"dataset missing uuid={uid} key={key}; run bootstrap first")
                ds_ids[key] = row.id

            # Drop prior probe chart if present
            probe = UUID("c0a8140c-0020-4000-8000-00000000ffff")
            old = db.session.query(Slice).filter(Slice.uuid == probe).one_or_none()
            if old is not None:
                db.session.delete(old)
                db.session.flush()

            for qty, dash_map in ((False, DASH_COST), (True, DASH_QTY)):
                for kind, dash_uuid in dash_map.items():
                    dash = (
                        db.session.query(Dashboard)
                        .filter(Dashboard.uuid == dash_uuid)
                        .one_or_none()
                    )
                    if dash is None:
                        report.errors.append(f"dashboard missing {kind} qty={qty} {dash_uuid}")
                        continue

                    slices = []
                    for spec in _specs_for(kind, qty=qty, ds_ids=ds_ids):
                        uid = _chart_uuid(kind, spec["index"], qty=qty)
                        suffix = " (qty)" if qty else ""
                        sl = _upsert_slice(
                            db.session,
                            Slice,
                            uid=uid,
                            name=f"{spec['name']}{suffix}",
                            ds_id=int(spec["params"]["datasource"].split("__")[0]),
                            viz_type=spec["viz"],
                            params=spec["params"],
                            report=report,
                        )
                        slices.append(sl)

                    dash.position_json = _layout(dash.dashboard_title, slices)
                    dash.slices = slices
                    meta = {}
                    if dash.json_metadata:
                        try:
                            meta = json.loads(dash.json_metadata)
                        except json.JSONDecodeError:
                            meta = {}
                    meta.setdefault("color_scheme", "")
                    meta["chart_configuration"] = {
                        str(sl.id): {"id": sl.id, "crossFilters": {"scope": "global", "chartsInScope": []}}
                        for sl in slices
                    }
                    dash.json_metadata = json.dumps(meta)
                    dash.published = True
                    report.dashboards_layouted += 1

            db.session.commit()
        except Exception as exc:  # noqa: BLE001
            db.session.rollback()
            report.errors.append(f"rollback: {exc!s}")
            report.errors.append(traceback.format_exc())

    return report


def main() -> int:
    report = seed()
    print("=== seed_superset_charts ===")
    print(
        f"charts: created={report.charts_created} updated={report.charts_updated} "
        f"dashboards_layouted={report.dashboards_layouted}"
    )
    if report.errors:
        print("errors:", file=sys.stderr)
        for line in report.errors:
            print(f"  - {line}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

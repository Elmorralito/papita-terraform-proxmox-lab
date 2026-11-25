#!/usr/bin/env python3
"""Fail if any EmbeddedDashboard.uuid != parent Dashboard.uuid."""

from __future__ import annotations


def main() -> int:
    from superset.app import create_app

    app = create_app()
    mismatches = 0
    with app.app_context():
        from superset.models.dashboard import Dashboard
        from superset.extensions import db

        for d in db.session.query(Dashboard).order_by(Dashboard.slug):
            emb = d.embedded[0] if d.embedded else None
            eu = getattr(emb, "uuid", None)
            ok = emb is not None and eu == d.uuid
            print(f"{d.slug}: dash={d.uuid} embedded={eu} ok={ok}")
            if not ok:
                mismatches += 1
    return 1 if mismatches else 0


if __name__ == "__main__":
    raise SystemExit(main())

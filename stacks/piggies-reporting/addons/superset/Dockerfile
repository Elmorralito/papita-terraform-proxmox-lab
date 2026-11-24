# Stock apache/superset image lacks a Postgres DB-API driver for SQLAlchemy.
# Use >=6.0.0 for SUPERSET_APP_ROOT / AppRootMiddleware (not in 4.1.x or 5.0.0).
# Build on a host with working DNS (VM builds often fail resolving pypi.org from BuildKit).
FROM apache/superset:6.0.0

USER root
RUN uv pip install --python /app/.venv/bin/python "psycopg2-binary>=2.9.9,<3"
USER superset

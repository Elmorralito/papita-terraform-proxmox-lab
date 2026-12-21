#!/usr/bin/env bash
# Disposable smoke: hatchet-lite:v0.114.2 migrations against postgres:18 (UTC).
# Does not touch misc-core. Exit 0 only when HTTP :8888 becomes ready.
set -euo pipefail

IMAGE_HATCHET="${IMAGE_HATCHET:-ghcr.io/hatchet-dev/hatchet/hatchet-lite:v0.114.2}"
IMAGE_PG="${IMAGE_PG:-docker.io/library/postgres:18}"
NET="hatchet-pg18-smoke-net"
PG="hatchet-pg18-smoke-db"
LITE="hatchet-pg18-smoke-lite"
PASS="${SMOKE_PG_PASSWORD:-hatchet-smoke}"

cleanup() {
  docker rm -f "$LITE" "$PG" >/dev/null 2>&1 || true
  docker network rm "$NET" >/dev/null 2>&1 || true
}
trap cleanup EXIT

cleanup
docker network create "$NET" >/dev/null

docker run -d --name "$PG" --network "$NET" \
  -e POSTGRES_USER=hatchet \
  -e POSTGRES_PASSWORD="$PASS" \
  -e POSTGRES_DB=hatchet \
  -e TZ=UTC \
  -e PGTZ=UTC \
  "$IMAGE_PG" \
  postgres -c max_connections=200 >/dev/null

echo "waiting for postgres:18..."
for _ in $(seq 1 60); do
  if docker exec "$PG" pg_isready -U hatchet -d hatchet >/dev/null 2>&1; then
    break
  fi
  sleep 1
done
grep -qi utc < <(docker exec "$PG" psql -U hatchet -d hatchet -c "SHOW timezone;")

docker run -d --name "$LITE" --network "$NET" \
  -e DATABASE_URL="postgresql://hatchet:${PASS}@${PG}:5432/hatchet?sslmode=disable" \
  -e DATABASE_MAX_CONNS=25 \
  -e SERVER_MSGQUEUE_KIND=postgres \
  -e SERVER_AUTH_COOKIE_DOMAIN=localhost \
  -e SERVER_AUTH_COOKIE_INSECURE=t \
  -e SERVER_URL=http://localhost:8888 \
  -e SERVER_GRPC_BIND_ADDRESS=0.0.0.0 \
  -e SERVER_GRPC_PORT=7070 \
  -e SERVER_GRPC_INSECURE=t \
  -e SERVER_GRPC_BROADCAST_ADDRESS=localhost:7070 \
  -e SERVER_INTERNAL_CLIENT_INTERNAL_GRPC_BROADCAST_ADDRESS=localhost:7070 \
  -e SERVER_AUTH_SET_EMAIL_VERIFIED=t \
  -e SERVER_DEFAULT_ENGINE_VERSION=V1 \
  -e ADMIN_EMAIL=admin@example.com \
  -e ADMIN_PASSWORD='Admin123!!' \
  -p 18888:8888 \
  "$IMAGE_HATCHET" >/dev/null

echo "waiting for hatchet-lite HTTP..."
ok=0
for _ in $(seq 1 90); do
  if curl -fsS "http://127.0.0.1:18888/" >/dev/null 2>&1; then
    ok=1
    break
  fi
  sleep 2
done

if [[ "$ok" -ne 1 ]]; then
  echo "FAIL: hatchet-lite did not become ready on postgres:18" >&2
  docker logs "$LITE" 2>&1 | tail -n 80 >&2 || true
  exit 1
fi

echo "OK: hatchet-lite:v0.114.2 ready against postgres:18 (UTC)"

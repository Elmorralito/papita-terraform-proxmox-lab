#!/usr/bin/env bash
# Merge SUPERSET_GUEST_TOKEN_JWT_SECRET into /opt/piggies-reporting/.env on VM 235.
# Source of truth: lab .secrets/piggies_superset_guest_jwt.txt (must match K8s SUPERSET_GUEST_TOKEN_SECRET).
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../../../.." && pwd)"
SECRET_FILE="${GUEST_JWT_SECRET_FILE:-${REPO_ROOT}/.secrets/piggies_superset_guest_jwt.txt}"
REMOTE_HOST="${PIGGIES_REPORTING_HOST:-172.16.20.12}"
REMOTE_USER="${PIGGIES_REPORTING_SSH_USER:-debian}"
REMOTE_ENV="${PIGGIES_REPORTING_ENV:-/opt/piggies-reporting/.env}"
SSH_OPTS=(-o BatchMode=yes -o ConnectTimeout=8 -o StrictHostKeyChecking=accept-new)

if [[ ! -r "${SECRET_FILE}" ]]; then
  echo "error: missing readable secret file: ${SECRET_FILE}" >&2
  exit 1
fi

SECRET="$(tr -d '[:space:]' <"${SECRET_FILE}")"
if [[ -z "${SECRET}" ]]; then
  echo "error: empty guest JWT secret in ${SECRET_FILE}" >&2
  exit 1
fi

if ! ping -c1 -W2 "${REMOTE_HOST}" >/dev/null 2>&1; then
  echo "error: ${REMOTE_HOST} unreachable (provision VM 235 first: stacks/piggies-reporting/infra manage=true)" >&2
  exit 1
fi

echo "Syncing SUPERSET_GUEST_TOKEN_JWT_SECRET → ${REMOTE_USER}@${REMOTE_HOST}:${REMOTE_ENV}"

line_tmp="$(mktemp)"
trap 'rm -f "${line_tmp}"' EXIT
printf 'SUPERSET_GUEST_TOKEN_JWT_SECRET=%s\n' "${SECRET}" >"${line_tmp}"
chmod 600 "${line_tmp}"

scp "${SSH_OPTS[@]}" "${line_tmp}" "${REMOTE_USER}@${REMOTE_HOST}:/tmp/piggies-guest-jwt.env.line"

# shellcheck disable=SC2029
ssh "${SSH_OPTS[@]}" "${REMOTE_USER}@${REMOTE_HOST}" bash -s -- "${REMOTE_ENV}" <<'REMOTE'
set -euo pipefail
ENV_PATH="$1"
LINE_FILE=/tmp/piggies-guest-jwt.env.line
mkdir -p "$(dirname "${ENV_PATH}")"
touch "${ENV_PATH}"
chmod 600 "${ENV_PATH}"
tmp="$(mktemp)"
awk -F= '$1 != "SUPERSET_GUEST_TOKEN_JWT_SECRET" { print }' "${ENV_PATH}" >"${tmp}"
cat "${LINE_FILE}" >>"${tmp}"
mv "${tmp}" "${ENV_PATH}"
chmod 600 "${ENV_PATH}"
rm -f "${LINE_FILE}"
REMOTE

if ssh "${SSH_OPTS[@]}" "${REMOTE_USER}@${REMOTE_HOST}" \
  "test -f /opt/piggies-reporting/docker-compose.yml"; then
  echo "Restarting compose so Superset picks up the guest JWT…"
  ssh "${SSH_OPTS[@]}" "${REMOTE_USER}@${REMOTE_HOST}" \
    "cd /opt/piggies-reporting && docker compose up -d --force-recreate"
else
  echo "note: compose not found under /opt/piggies-reporting yet — JWT written; deploy addons/ next"
fi

echo "OK: guest JWT synced (value not logged)."

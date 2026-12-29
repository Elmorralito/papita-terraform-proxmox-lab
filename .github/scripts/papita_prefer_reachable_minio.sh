#!/usr/bin/env bash
# Point a copied backend.hcl at whichever MinIO address answers.
# Tailscale http://<MINIO_TAILSCALE_HOST>:9000 is preferred when reachable;
# LAN http://<MINIO_LAN_HOST>:9000 is the fallback (docs/STATE.md) when the runner has no Tailscale route.
#
# Usage: papita_prefer_reachable_minio.sh path/to/backend.hcl
set -euo pipefail

file="${1:-}"
if [[ -z "$file" || ! -f "$file" ]]; then
  echo "No backend.hcl to adjust (${file:-empty path})"
  exit 0
fi

ts_host="${MINIO_TAILSCALE_HOST:-$(grep -oE '100\.[0-9]+\.[0-9]+\.[0-9]+' "$file" | head -n1 || true)}"
lan_host="${MINIO_LAN_HOST:-172.16.0.99}"
if [[ -z "$ts_host" ]] || ! grep -q "${ts_host}:9000" "$file"; then
  exit 0
fi

tcp_open() {
  local host="$1"
  local port="$2"
  timeout 3 bash -c "echo >/dev/tcp/${host}/${port}" >/dev/null 2>&1
}

publish_endpoint() {
  local url="$1"
  if [[ -n "${GITHUB_ENV:-}" ]]; then
    echo "TF_VAR_minio_endpoint=${url}" >> "$GITHUB_ENV"
  fi
  # Same-step callers (Terraformer plan/apply) cannot see GITHUB_ENV yet.
  printf '%s\n' "$url" > "${file}.chosen-endpoint"
}

if tcp_open "$ts_host" "9000"; then
  echo "MinIO Tailscale reachable (${ts_host}:9000)"
  publish_endpoint "http://${ts_host}:9000"
  exit 0
fi

if tcp_open "$lan_host" "9000"; then
  echo "::warning::MinIO Tailscale ${ts_host}:9000 has no route; using LAN ${lan_host}:9000"
  tmp="$(mktemp)"
  sed "s|http://${ts_host}:9000|http://${lan_host}:9000|g" "$file" > "$tmp"
  mv "$tmp" "$file"
  publish_endpoint "http://${lan_host}:9000"
  exit 0
fi

echo "::warning::MinIO unreachable on Tailscale (${ts_host}:9000) and LAN (${lan_host}:9000)"
exit 0

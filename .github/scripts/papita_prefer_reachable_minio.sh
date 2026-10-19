#!/usr/bin/env bash
# Point a copied backend.hcl at whichever MinIO address answers.
# Tailscale http://100.81.26.61:9000 is the default; LAN http://172.16.0.99:9000
# is the same QDevice API (docs/STATE.md) when the runner has no Tailscale route.
#
# Usage: papita_prefer_reachable_minio.sh path/to/backend.hcl
set -euo pipefail

file="${1:-}"
if [[ -z "$file" || ! -f "$file" ]]; then
  echo "No backend.hcl to adjust (${file:-empty path})"
  exit 0
fi

if ! grep -q '100\.81\.26\.61:9000' "$file"; then
  exit 0
fi

tcp_open() {
  local host="$1"
  local port="$2"
  timeout 3 bash -c "echo >/dev/tcp/${host}/${port}" >/dev/null 2>&1
}

if tcp_open "100.81.26.61" "9000"; then
  echo "MinIO Tailscale reachable (100.81.26.61:9000)"
  exit 0
fi

if tcp_open "172.16.0.99" "9000"; then
  echo "::warning::MinIO Tailscale 100.81.26.61:9000 has no route; using LAN 172.16.0.99:9000"
  tmp="$(mktemp)"
  sed 's|http://100.81.26.61:9000|http://172.16.0.99:9000|g' "$file" > "$tmp"
  mv "$tmp" "$file"
  exit 0
fi

echo "::warning::MinIO unreachable on Tailscale (100.81.26.61:9000) and LAN (172.16.0.99:9000)"
exit 0

#!/usr/bin/env bash
# Prepare a papita-lab (or similar) runner for hashicorp/setup-terraform + Proxmox HTTP.
#
# - unzip: setup-terraform unpacks the official zip with the unzip binary
# - MagicDNS: PROXMOX_VE_ENDPOINT may be a *.ts.net name that systemd-resolved
#   does not answer; query Tailscale's resolver, then fall back to pve-001 LAN.
#   Passwordless sudo is optional: if /etc/hosts cannot be updated, later steps
#   use PAPITA_PROXMOX_ENDPOINT (same URL with the resolved IP; TLS verification
#   requires matching hostname resolution via MagicDNS or /etc/hosts).
#
# Safe on ubuntu-latest (unzip already present; empty endpoint → DNS no-op).
set -euo pipefail

ensure_unzip() {
  if command -v unzip >/dev/null 2>&1; then
    echo "unzip: $(command -v unzip)"
    return 0
  fi
  echo "Installing unzip (required by hashicorp/setup-terraform)"
  if ! command -v apt-get >/dev/null 2>&1; then
    echo "::error::unzip is missing and apt-get is unavailable on this runner"
    return 1
  fi
  sudo -n apt-get update -qq
  sudo -n apt-get install -y unzip
}

host_from_url() {
  local u="${1:-}"
  u="${u#https://}"
  u="${u#http://}"
  u="${u%%/*}"
  u="${u%%:*}"
  printf '%s' "$u"
}

ipv4_from_dig() {
  local host="$1"
  local ns="${2:-100.100.100.100}"
  if ! command -v dig >/dev/null 2>&1; then
    return 0
  fi
  dig +short +time=2 +tries=1 @"${ns}" "${host}" A 2>/dev/null \
    | awk '/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/ { print; exit }'
}

# https://host:8006/path -> https://<ip>:8006/path
rewrite_endpoint_host() {
  local url="$1"
  local ip="$2"
  local scheme rest hostport path port
  scheme="${url%%://*}"
  rest="${url#*://}"
  hostport="${rest%%/*}"
  path=""
  if [[ "$rest" == *"/"* ]]; then
    path="/${rest#*/}"
  fi
  port=""
  if [[ "$hostport" == *:* ]]; then
    port=":${hostport##*:}"
  fi
  printf '%s://%s%s%s' "$scheme" "$ip" "$port" "$path"
}

append_hosts() {
  local line="$1"
  if [[ -w /etc/hosts ]]; then
    printf '%s\n' "$line" >> /etc/hosts
    return 0
  fi
  if command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
    printf '%s\n' "$line" | sudo -n tee -a /etc/hosts >/dev/null
    return 0
  fi
  return 1
}

publish_ip_endpoint() {
  local url="$1"
  local ip="$2"
  local rewritten
  rewritten="$(rewrite_endpoint_host "$url" "$ip")"
  if [[ -z "${GITHUB_ENV:-}" ]]; then
    echo "::error::Cannot update /etc/hosts and GITHUB_ENV is unset; cannot publish ${rewritten}"
    return 1
  fi
  echo "PAPITA_PROXMOX_ENDPOINT=${rewritten}" >> "$GITHUB_ENV"
  echo "::warning::Cannot update /etc/hosts without a password. Later steps use ${rewritten} (PAPITA_PROXMOX_ENDPOINT); strict TLS verification requires DNS or /etc/hosts resolution of the cert hostname."
}

ensure_endpoint_dns() {
  local url="${PROXMOX_VE_ENDPOINT:-${TF_VAR_proxmox_endpoint:-}}"
  if [[ -z "$url" ]]; then
    echo "No PROXMOX_VE_ENDPOINT / TF_VAR_proxmox_endpoint — skip DNS check"
    return 0
  fi
  local host
  host="$(host_from_url "$url")"
  if [[ -z "$host" ]]; then
    echo "::warning::Could not parse host from Proxmox endpoint"
    return 0
  fi
  echo "::add-mask::${host}"
  if getent hosts "$host" >/dev/null 2>&1; then
    echo "DNS ok for PROXMOX_VE_ENDPOINT host"
    return 0
  fi

  local ip=""
  ip="$(ipv4_from_dig "$host" "100.100.100.100" || true)"
  if [[ -z "$ip" ]]; then
    ip="$(ipv4_from_dig "$host" || true)"
  fi
  # Documented ring0 for pve-001 when MagicDNS is down on the runner.
  if [[ -z "$ip" && ( "$host" == *"pve-endpoint-node-oldtimers"* || "$host" == *"pve-cluster-endpoint"* ) ]]; then
    ip="172.16.0.101"
    echo "::warning::MagicDNS failed for PROXMOX_VE_ENDPOINT host; mapping to pve-001 LAN fallback (docs/RUNNER.md)"
  fi
  if [[ -z "$ip" ]]; then
    echo "::error::Cannot resolve PROXMOX_VE_ENDPOINT host. Set PROXMOX_VE_ENDPOINT to a reachable IP or enable Tailscale MagicDNS on the runner."
    return 1
  fi

  if [[ -f /etc/hosts ]] && grep -Eq "[[:space:]]${host}([[:space:]]|$)" /etc/hosts; then
    echo "/etc/hosts already has an entry for PROXMOX_VE_ENDPOINT host"
  elif append_hosts "${ip} ${host}"; then
    echo "Mapped PROXMOX_VE_ENDPOINT host in /etc/hosts"
  else
    publish_ip_endpoint "$url" "$ip"
    return 0
  fi
  getent hosts "$host" >/dev/null || {
    echo "::error::Still cannot resolve PROXMOX_VE_ENDPOINT host after /etc/hosts update"
    return 1
  }
}

ensure_unzip
ensure_endpoint_dns

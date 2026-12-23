#!/usr/bin/env bash
# Map TrueNAS CI env onto Terraform variables. Never print secret values.
#
# Sources (first win):
#   TF_VAR_truenas_api_key, else TRUENAS_API_KEY (repo secret)
#   TF_VAR_truenas_endpoint, else TRUENAS_ENDPOINT, else cluster-facts host
#   TF_VAR_nfs_hosts, else TRUENAS_NFS_HOSTS, else cluster-facts PVE node IPs
#   TF_VAR_nfs_direct_hosts, else TRUENAS_NFS_DIRECT_HOSTS, else cluster-facts
#     K8s worker IPs that mount NFS directly
#   TF_VAR_cloud_backup_*, else PAPITA_CLOUD_BACKUP_ENV
#     (default ~/.config/papita/cloud-backup.env on the lab runner)
# Never print secret values or derived endpoints.
#
# Usage:
#   # shellcheck source=.github/scripts/papita_export_truenas.sh
#   source "${ROOT}/.github/scripts/papita_export_truenas.sh"
#   papita_export_truenas --require
#
# shellcheck shell=bash

papita_export_truenas() {
  local require=0
  local arg
  for arg in "$@"; do
    case "$arg" in
      --require) require=1 ;;
      *)
        echo "::error::papita_export_truenas: unknown arg: ${arg}"
        return 2
        ;;
    esac
  done

  export TF_VAR_adopt=true

  if [[ -z "${TF_VAR_truenas_api_key:-}" && -n "${TRUENAS_API_KEY:-}" ]]; then
    export TF_VAR_truenas_api_key="${TRUENAS_API_KEY}"
  fi
  if [[ -z "${TF_VAR_truenas_endpoint:-}" && -n "${TRUENAS_ENDPOINT:-}" ]]; then
    export TF_VAR_truenas_endpoint="${TRUENAS_ENDPOINT}"
  fi
  if [[ -z "${TF_VAR_nfs_hosts:-}" && -n "${TRUENAS_NFS_HOSTS:-}" ]]; then
    export TF_VAR_nfs_hosts="${TRUENAS_NFS_HOSTS}"
  fi
  if [[ -z "${TF_VAR_nfs_direct_hosts:-}" && -n "${TRUENAS_NFS_DIRECT_HOSTS:-}" ]]; then
    export TF_VAR_nfs_direct_hosts="${TRUENAS_NFS_DIRECT_HOSTS}"
  fi

  local cloud_env="${PAPITA_CLOUD_BACKUP_ENV:-${HOME}/.config/papita/cloud-backup.env}"
  if [[ -r "$cloud_env" ]]; then
    local key value
    while IFS='=' read -r key value; do
      case "$key" in
        TF_VAR_cloud_backup_bucket | TF_VAR_cloud_backup_s3_access_key_id | TF_VAR_cloud_backup_s3_secret_access_key | TF_VAR_cloud_backup_restic_password)
          if [[ -z "${!key:-}" && -n "$value" ]]; then
            export "$key=$value"
          fi
          ;;
      esac
    done <"$cloud_env"
  fi
  if [[ -z "${TF_VAR_cloud_backup_enabled:-}" ]]; then
    if [[ -n "${TF_VAR_cloud_backup_bucket:-}" && -n "${TF_VAR_cloud_backup_s3_access_key_id:-}" && -n "${TF_VAR_cloud_backup_s3_secret_access_key:-}" && -n "${TF_VAR_cloud_backup_restic_password:-}" ]]; then
      export TF_VAR_cloud_backup_enabled=true
    else
      export TF_VAR_cloud_backup_enabled=false
    fi
  fi

  local facts="${ROOT:-}/modules/cluster-facts/main.tf"
  if [[ -f "$facts" ]]; then
    if [[ -z "${TF_VAR_truenas_endpoint:-}" ]]; then
      TF_VAR_truenas_endpoint="$(
        python3 - "$facts" <<'PY'
import re, sys
text = open(sys.argv[1], encoding="utf-8").read()
block = re.search(r"truenas\s*=\s*\{(.*?)\n  \}", text, re.S)
if not block:
    raise SystemExit(0)
host = re.search(r'host\s*=\s*"([^"]+)"', block.group(1))
if host:
    print(f"wss://{host.group(1)}/api/current")
PY
      )"
      if [[ -n "${TF_VAR_truenas_endpoint:-}" ]]; then
        export TF_VAR_truenas_endpoint
      fi
    fi
    if [[ -z "${TF_VAR_nfs_hosts:-}" ]]; then
      TF_VAR_nfs_hosts="$(
        python3 - "$facts" <<'PY'
import json, re, sys
text = open(sys.argv[1], encoding="utf-8").read()
block = re.search(r"nfs_client_hosts_documented\s*=\s*\[(.*?)\]", text, re.S)
if block:
    print(json.dumps(re.findall(r'"([^"]+)"', block.group(1))))
PY
      )"
      if [[ -n "${TF_VAR_nfs_hosts:-}" ]]; then
        export TF_VAR_nfs_hosts
      fi
    fi
    if [[ -z "${TF_VAR_nfs_direct_hosts:-}" ]]; then
      TF_VAR_nfs_direct_hosts="$(
        python3 - "$facts" <<'PY'
import json, re, sys
text = open(sys.argv[1], encoding="utf-8").read()
block = re.search(r"nfs_direct_hosts\s*=\s*\[(.*?)\]", text, re.S)
if block:
    print(json.dumps(re.findall(r'"([^"]+)"', block.group(1))))
PY
      )"
      if [[ -n "${TF_VAR_nfs_direct_hosts:-}" ]]; then
        export TF_VAR_nfs_direct_hosts
      fi
    fi
  fi

  if [[ "$require" -eq 1 ]]; then
    if [[ -z "${TF_VAR_truenas_api_key:-}" ]]; then
      echo "::error::TrueNAS API key required (TRUENAS_API_KEY or TF_VAR_truenas_api_key)"
      return 1
    fi
    if [[ -z "${TF_VAR_truenas_endpoint:-}" ]]; then
      echo "::error::TrueNAS endpoint required (TRUENAS_ENDPOINT or TF_VAR_truenas_endpoint)"
      return 1
    fi
    if [[ -z "${TF_VAR_nfs_hosts:-}" ]]; then
      echo "::error::TrueNAS NFS host allow-list required (TRUENAS_NFS_HOSTS or TF_VAR_nfs_hosts)"
      return 1
    fi
    if [[ -z "${TF_VAR_nfs_direct_hosts:-}" ]]; then
      echo "::error::TrueNAS NFS direct-host allow-list required (TRUENAS_NFS_DIRECT_HOSTS or TF_VAR_nfs_direct_hosts)"
      return 1
    fi
  fi
}

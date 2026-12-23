#!/usr/bin/env bash
# Map TrueNAS CI env onto Terraform variables. Never print secret values.
#
# Sources (first win):
#   TF_VAR_truenas_api_key, else TRUENAS_API_KEY (repo secret)
#   TF_VAR_truenas_endpoint, else TRUENAS_ENDPOINT, else cluster-facts host
#   TF_VAR_nfs_networks, else TRUENAS_NFS_NETWORKS, else cluster-facts lan_cidr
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
  if [[ -z "${TF_VAR_nfs_networks:-}" && -n "${TRUENAS_NFS_NETWORKS:-}" ]]; then
    export TF_VAR_nfs_networks="${TRUENAS_NFS_NETWORKS}"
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
    if [[ -z "${TF_VAR_nfs_networks:-}" ]]; then
      TF_VAR_nfs_networks="$(
        python3 - "$facts" <<'PY'
import json, re, sys
text = open(sys.argv[1], encoding="utf-8").read()
cidr = re.search(r'lan_cidr\s*=\s*"([^"]+)"', text)
if cidr:
    print(json.dumps([cidr.group(1)]))
PY
      )"
      if [[ -n "${TF_VAR_nfs_networks:-}" ]]; then
        export TF_VAR_nfs_networks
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
    if [[ -z "${TF_VAR_nfs_networks:-}" ]]; then
      echo "::error::TrueNAS NFS allow-list required (TRUENAS_NFS_NETWORKS or TF_VAR_nfs_networks)"
      return 1
    fi
  fi
}

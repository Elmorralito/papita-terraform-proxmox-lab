#!/usr/bin/env bash
# Map TrueNAS CI env onto Terraform variables. Never print secret values.
#
# Sources (first win):
#   TF_VAR_truenas_api_key, else TRUENAS_API_KEY (repo secret)
#   TF_VAR_truenas_endpoint, else TRUENAS_ENDPOINT, else cluster-facts host
#   TF_VAR_nfs_hosts, else TRUENAS_NFS_HOSTS, else cluster-facts PVE node IPs
#   TF_VAR_nfs_direct_hosts, else TRUENAS_NFS_DIRECT_HOSTS, else cluster-facts
#     K8s worker IPs that mount NFS directly
#   TF_VAR_cloud_backup_*, else AWS SSM Parameter Store
#     /papita/lab/cloud-backup/* read with the job's AWS credentials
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

  if [[ -n "${AWS_ACCESS_KEY_ID:-}" && -n "${AWS_SECRET_ACCESS_KEY:-}" ]]; then
    local cloud_exports key value
    cloud_exports="$(python3 - <<'PY'
import datetime
import hashlib
import hmac
import json
import os
import sys
import urllib.error
import urllib.request

region = os.environ.get("PAPITA_CLOUD_BACKUP_SSM_REGION", "us-east-2")
prefix = "/papita/lab/cloud-backup"
names = {
    f"{prefix}/bucket": "TF_VAR_cloud_backup_bucket",
    f"{prefix}/s3-access-key-id": "TF_VAR_cloud_backup_s3_access_key_id",
    f"{prefix}/s3-writer-secret": "TF_VAR_cloud_backup_s3_secret_access_key",  # papita: allow-secret SSM parameter name, not a value
    f"{prefix}/restic-repo": "TF_VAR_cloud_backup_restic_password",
}
wanted = [name for name, var in names.items() if not os.environ.get(var)]
if not wanted:
    sys.exit(0)

host = f"ssm.{region}.amazonaws.com"
body = json.dumps({"Names": wanted, "WithDecryption": True}).encode()
now = datetime.datetime.now(datetime.timezone.utc)
amz = now.strftime("%Y%m%dT%H%M%SZ")
day = now.strftime("%Y%m%d")
payload = hashlib.sha256(body).hexdigest()
headers = {
    "content-type": "application/x-amz-json-1.1",
    "host": host,
    "x-amz-content-sha256": payload,
    "x-amz-date": amz,
    "x-amz-target": "AmazonSSM.GetParameters",
}
token = os.environ.get("AWS_SESSION_TOKEN", "")
if token:
    headers["x-amz-security-token"] = token
signed = ";".join(sorted(headers))
canonical_headers = "".join(f"{k}:{headers[k]}\n" for k in sorted(headers))
canonical = f"POST\n/\n\n{canonical_headers}\n{signed}\n{payload}"
scope = f"{day}/{region}/ssm/aws4_request"
to_sign = f"AWS4-HMAC-SHA256\n{amz}\n{scope}\n{hashlib.sha256(canonical.encode()).hexdigest()}"

def sign(key, message):
    return hmac.new(key, message.encode(), hashlib.sha256).digest()

secret = os.environ["AWS_SECRET_ACCESS_KEY"]
signing = sign(sign(sign(sign(("AWS4" + secret).encode(), day), region), "ssm"), "aws4_request")
signature = hmac.new(signing, to_sign.encode(), hashlib.sha256).hexdigest()
headers["authorization"] = (
    f"AWS4-HMAC-SHA256 Credential={os.environ['AWS_ACCESS_KEY_ID']}/{scope}, "
    f"SignedHeaders={signed}, Signature={signature}"
)
request = urllib.request.Request(f"https://{host}/", data=body, headers=headers, method="POST")
try:
    with urllib.request.urlopen(request, timeout=15) as response:
        result = json.load(response)
except urllib.error.HTTPError as exc:
    print(f"::warning::Cloud backup SSM parameters could not be read (HTTP {exc.code})", file=sys.stderr)
    sys.exit(0)
except urllib.error.URLError:
    print("::warning::Cloud backup SSM parameters could not be read", file=sys.stderr)
    sys.exit(0)

for item in result.get("Parameters", []):
    var = names.get(item.get("Name"))
    value = item.get("Value", "")
    if var and value and "\n" not in value:
        print(f"{var}={value}")
PY
)" || cloud_exports=""
    while IFS='=' read -r key value; do
      case "$key" in
        TF_VAR_cloud_backup_bucket | TF_VAR_cloud_backup_s3_access_key_id | TF_VAR_cloud_backup_s3_secret_access_key | TF_VAR_cloud_backup_restic_password)
          if [[ -z "${!key:-}" && -n "$value" ]]; then
            export "$key=$value"
          fi
          ;;
      esac
    done <<<"$cloud_exports"
  fi
  if [[ -z "${TF_VAR_cloud_backup_enabled:-}" ]]; then
    if [[ -n "${TF_VAR_cloud_backup_bucket:-}" && -n "${TF_VAR_cloud_backup_s3_access_key_id:-}" && -n "${TF_VAR_cloud_backup_s3_secret_access_key:-}" && -n "${TF_VAR_cloud_backup_restic_password:-}" ]]; then
      export TF_VAR_cloud_backup_enabled=true
    else
      export TF_VAR_cloud_backup_enabled=false
    fi
  fi
  echo "cloud_backup_enabled=${TF_VAR_cloud_backup_enabled}"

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

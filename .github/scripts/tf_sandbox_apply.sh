#!/usr/bin/env bash
# Ephemeral PR sandbox: apply against an isolated MinIO state key, then destroy.
# Modes: MODE=apply (plan+apply) | MODE=destroy (teardown only).
# See docs/SANDBOX-PR-APPLY.md
#
# Required env:
#   PR_NUMBER, WORKING_DIRECTORY, PROD_STATE_KEY, CLIENT_ID, MODE
# Optional:
#   TF_DATA_DIR, MANAGE (default true)
set -euo pipefail

: "${PR_NUMBER:?PR_NUMBER required}"
: "${WORKING_DIRECTORY:?WORKING_DIRECTORY required}"
: "${PROD_STATE_KEY:?PROD_STATE_KEY required}"
: "${CLIENT_ID:?CLIENT_ID required}"
: "${MODE:?MODE required (apply|destroy)}"

MANAGE="${MANAGE:-true}"
ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
INFRA="${ROOT}/${WORKING_DIRECTORY}"

if [[ "$MODE" != "apply" && "$MODE" != "destroy" ]]; then
  echo "::error::MODE must be apply or destroy (got ${MODE})"
  exit 1
fi

# Production key: clients/<id>/<env>/terraform.tfstate
# Sandbox key:    clients/<id>/<env>/pr-<N>/terraform.tfstate
if [[ "$PROD_STATE_KEY" == *"/pr-"* ]]; then
  echo "::error::PROD_STATE_KEY already looks like a sandbox key: ${PROD_STATE_KEY}"
  exit 1
fi
if [[ "$PROD_STATE_KEY" != */terraform.tfstate ]]; then
  echo "::error::PROD_STATE_KEY must end with /terraform.tfstate (got ${PROD_STATE_KEY})"
  exit 1
fi

SANDBOX_STATE_KEY="${PROD_STATE_KEY%/terraform.tfstate}/pr-${PR_NUMBER}/terraform.tfstate"

case "$SANDBOX_STATE_KEY" in
  */pr-[1-9]*/*) ;;
  *)
    echo "::error::Refusing non-PR sandbox key: ${SANDBOX_STATE_KEY}"
    exit 1
    ;;
esac

if [[ "$SANDBOX_STATE_KEY" == "$PROD_STATE_KEY" ]]; then
  echo "::error::Sandbox key equals production key — abort"
  exit 1
fi

echo "mode=${MODE}"
echo "sandbox_state_key=${SANDBOX_STATE_KEY}"
echo "prod_state_key=${PROD_STATE_KEY} (untouched)"

# Pick a free VMID in 850–899. Prefer PR-derived slot; scan forward on conflict.
# Allows reuse when name matches this PR (re-run). Fails if band exhausted.
# Stdout must be ONLY the VMID integer (warnings/errors go to stderr).
pick_sandbox_vmid() {
  local prefer=$((850 + (PR_NUMBER % 50)))
  local want_suffix="-pr-${PR_NUMBER}"
  local endpoint="${PROXMOX_VE_ENDPOINT:-}"
  local token="FAKESECRET_a3b4c5d6e7f8g9h0i1j2"
  local resources=""

  if [[ -n "$endpoint" && -n "$token" ]]; then
    endpoint="${endpoint%/}"
    local url="${endpoint}/api2/json/cluster/resources?type=vm"
    set +e
    # Lab PVE uses a self-signed cert until the SAN matches Tailscale (docs/RUNNER.md).
    # Mirror Terraform's PROXMOX_VE_INSECURE; verify TLS when insecure is not set.
    if [[ "${PROXMOX_VE_INSECURE:-false}" == "true" ]]; then
      # nosemgrep: trailofbits.generic.curl-insecure.curl-insecure
      resources=$(curl -fsS -k \
        -H "Authorization: PVEAPIToken=${token}" \
        "$url" 2>/dev/null)
    else
      resources=$(curl -fsS \
        -H "Authorization: PVEAPIToken=${token}" \
        "$url" 2>/dev/null)
    fi
    local curl_rc=$?
    set -e
    if [[ "$curl_rc" -ne 0 || -z "$resources" ]]; then
      echo "::warning::Proxmox VMID preflight unavailable; using derived VMID ${prefer}" >&2
      echo "$prefer"
      return 0
    fi
  else
    echo "::warning::PROXMOX_VE_* unset; using derived VMID ${prefer}" >&2
    echo "$prefer"
    return 0
  fi

  python3 - "$prefer" "$want_suffix" "$resources" <<'PY'
import json, sys
prefer = int(sys.argv[1])
suffix = sys.argv[2]
data = json.loads(sys.argv[3]).get("data") or []
by_vmid = {}
for row in data:
    vmid = row.get("vmid")
    if vmid is None:
        continue
    by_vmid[int(vmid)] = str(row.get("name") or "")

def ok(vmid: int) -> bool:
    if vmid not in by_vmid:
        return True
    name = by_vmid[vmid]
    return name.endswith(suffix)

# Start at preferred slot, walk the 50-slot band.
for i in range(50):
    vmid = 850 + ((prefer - 850 + i) % 50)
    if ok(vmid):
        print(vmid)
        sys.exit(0)
print("none", file=sys.stderr)
sys.exit(2)
PY
}

cd "$INFRA"
test -f backend.hcl.example
cp -f backend.hcl.example backend.hcl
printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf

terraform init -input=false -reconfigure \
  -backend-config=backend.hcl \
  -backend-config="key=${SANDBOX_STATE_KEY}"

if [[ "$SANDBOX_STATE_KEY" != *"/pr-${PR_NUMBER}/"* ]]; then
  echo "::error::Sandbox key lost PR segment after init"
  exit 1
fi

export TF_VAR_use_fixture=false
export TF_VAR_use_remote_state=true
export TF_VAR_manage="${MANAGE}"
export TF_VAR_sandbox_pr="${PR_NUMBER}"

drop_state_objects() {
  if command -v aws >/dev/null 2>&1 && [[ -n "${AWS_ACCESS_KEY_ID:-}" ]]; then
    ENDPOINT=$(awk -F'"' '/s3[[:space:]]*=/ {print $2; exit}' backend.hcl.example || true)
    BUCKET=$(awk -F'"' '/^bucket/ {print $2; exit}' backend.hcl.example || true)
    if [[ -n "$ENDPOINT" && -n "$BUCKET" ]]; then
      aws --endpoint-url "$ENDPOINT" s3 rm "s3://${BUCKET}/${SANDBOX_STATE_KEY}" || true
      aws --endpoint-url "$ENDPOINT" s3 rm "s3://${BUCKET}/${SANDBOX_STATE_KEY}.tflock" || true
    fi
  else
    echo "::notice::aws CLI unavailable — MinIO PR state key may remain until manual delete"
  fi
}

if [[ "$MODE" == "apply" ]]; then
  VMID=$(pick_sandbox_vmid) || {
    echo "::error::No free sandbox VMID in band 850–899 (cleanup abandoned PR sandboxes)"
    exit 1
  }
  # Guard against polluted stdout (warnings must never land in TF_VAR_sandbox_vmid).
  if [[ ! "$VMID" =~ ^[0-9]+$ ]] || [[ "$VMID" -lt 850 || "$VMID" -gt 899 ]]; then
    echo "::error::pick_sandbox_vmid returned invalid VMID: ${VMID@Q}"
    exit 1
  fi
  export TF_VAR_sandbox_vmid="${VMID}"
  echo "sandbox_vmid=${VMID}"

  echo "::group::Sandbox plan"
  set +e
  terraform plan -input=false -no-color -detailed-exitcode -out=tfplan.sandbox 2>&1 \
    | tee "${ROOT}/${CLIENT_ID}.sandbox-plan.txt"
  plan_code=${PIPESTATUS[0]}
  set -e
  echo "::endgroup::"
  if [[ "$plan_code" -eq 1 ]]; then
    echo "::error::Sandbox plan failed"
    exit 1
  fi

  echo "::group::Sandbox apply"
  set +e
  terraform apply -input=false -auto-approve -no-color tfplan.sandbox 2>&1 \
    | tee "${ROOT}/${CLIENT_ID}.sandbox-apply.txt"
  apply_code=${PIPESTATUS[0]}
  set -e
  echo "::endgroup::"
  if [[ "$apply_code" -ne 0 ]]; then
    echo "::error::Sandbox apply failed (exit ${apply_code}); destroy step should still run"
    exit 1
  fi
  echo "Sandbox apply succeeded"
  exit 0
fi

# MODE=destroy — use state as source of truth (VMID may differ from PR%50 after preflight).
echo "::group::Sandbox destroy"
set +e
terraform destroy -input=false -auto-approve -refresh=false -no-color 2>&1 \
  | tee "${ROOT}/${CLIENT_ID}.sandbox-destroy.txt"
destroy_code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"
if [[ "$destroy_code" -ne 0 ]]; then
  echo "::error::Sandbox destroy failed (exit ${destroy_code}). Check Proxmox guests named *-pr-${PR_NUMBER} and MinIO key ${SANDBOX_STATE_KEY}."
  exit 1
fi
echo "destroy succeeded"
drop_state_objects
exit 0

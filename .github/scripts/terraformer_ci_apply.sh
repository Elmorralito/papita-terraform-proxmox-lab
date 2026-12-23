#!/usr/bin/env bash
# GHA-native Terraformer apply for one project (see terraformer.yaml).
# Modes: MODE=live (spokes) or truenas. Hub apply is refused.
#
# Env: PROJECT_NAME, PROJECT_DIR, MODE
#      TF_VAR_manage (default true for live apply)
set -euo pipefail

: "${PROJECT_NAME:?}"
: "${PROJECT_DIR:?}"
: "${MODE:?}"

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
INFRA="${ROOT}/${PROJECT_DIR}"
OUT="${ROOT}/${PROJECT_NAME}.terraformer-apply.txt"
cd "$INFRA"

echo "## Terraformer Apply 🚀"
echo "Project: \`${PROJECT_NAME}\`  ·  Dir: \`${PROJECT_DIR}\`  ·  Mode: \`${MODE}\`"
echo

if [[ "$MODE" == "hub" || "$MODE" == "fixture" ]]; then
  echo "::error::Terraformer apply refused for mode=${MODE} (only live spokes and TrueNAS are deployable via comment)"
  exit 1
fi

use_chosen_minio_endpoint() {
  local chosen="backend.hcl.chosen-endpoint"
  if [[ -f "$chosen" ]]; then
    TF_VAR_minio_endpoint="$(cat "$chosen")"
    export TF_VAR_minio_endpoint
  fi
}

if [[ "$MODE" == "truenas" ]]; then
  # shellcheck source=.github/scripts/papita_export_truenas.sh
  source "${ROOT}/.github/scripts/papita_export_truenas.sh"
  papita_export_truenas --require
  cp -f backend.hcl.example backend.hcl
  /bin/bash "${ROOT}/.github/scripts/papita_prefer_reachable_minio.sh" backend.hcl
  use_chosen_minio_endpoint
  terraform init -input=false -reconfigure -backend-config=backend.hcl

  echo "::group::Terraformer plan (pre-apply)"
  set +e
  terraform plan -input=false -no-color -detailed-exitcode \
    -var=adopt=true \
    -out=tfplan.terraformer 2>&1 | tee "$OUT"
  plan_code=${PIPESTATUS[0]}
  set -e
  echo "::endgroup::"
  if [[ "$plan_code" -eq 1 ]]; then
    echo "::error::Terraformer plan failed for ${PROJECT_NAME} before apply"
    exit 1
  fi

  /bin/bash "${ROOT}/.github/scripts/tfplan_apply_dry_run.sh" tfplan.terraformer

  echo "::group::Terraformer apply"
  set +e
  terraform apply -input=false -auto-approve -no-color tfplan.terraformer 2>&1 | tee -a "$OUT"
  apply_code=${PIPESTATUS[0]}
  set -e
  echo "::endgroup::"
  if [[ "$apply_code" -ne 0 ]]; then
    echo "::error::Terraformer apply failed for ${PROJECT_NAME} (exit ${apply_code})"
    exit 1
  fi

  echo "Terraformer apply succeeded for ${PROJECT_NAME}"
  exit 0
fi

if [[ "$MODE" != "live" ]]; then
  echo "::error::Unknown MODE=${MODE}"
  exit 1
fi

# papita-lab runner defaults for QEMU snippet upload + guest cloud-init SSH.
# shellcheck source=.github/scripts/papita_export_lab_ssh.sh
source "${ROOT}/.github/scripts/papita_export_lab_ssh.sh"

tf_parallelism_args() {
  if [[ "$PROJECT_NAME" == "k8s-ha" ]]; then
    printf '%s\n' "-parallelism=1"
  fi
}

# Fail closed before plan/apply so we never destroy snippets then fail mid-upload.
papita_export_lab_ssh --require
cp -f backend.hcl.example backend.hcl
/bin/bash "${ROOT}/.github/scripts/papita_prefer_reachable_minio.sh" backend.hcl
use_chosen_minio_endpoint
printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf
export TF_VAR_use_fixture=false
export TF_VAR_use_remote_state=true
export TF_VAR_manage="${TF_VAR_manage:-true}"

# Comment apply does not go through dispatch-apply, which is what normally
# exports the registry vztmpl. Without it, manage=true plans a null template.
if [[ -z "${TF_VAR_ostemplate:-}" && -f "${ROOT}/connectors/clients.registry.yaml" ]]; then
  TF_VAR_ostemplate="$(
    python3 - "$PROJECT_NAME" "${ROOT}/connectors/clients.registry.yaml" <<'PY'
import sys
from pathlib import Path

name, path = sys.argv[1], Path(sys.argv[2])
in_client = False
found = ""
for raw in path.read_text().splitlines():
    if raw.startswith("  ") and not raw.startswith("   ") and raw.rstrip().endswith(":"):
        in_client = raw.strip()[:-1] == name
        continue
    if not in_client:
        continue
    if raw.startswith("    ostemplate:"):
        found = raw.split(":", 1)[1].strip().strip("\"'")
        break
print(found)
PY
  )"
  if [[ -n "${TF_VAR_ostemplate}" ]]; then
    export TF_VAR_ostemplate
    echo "Using registry ostemplate for ${PROJECT_NAME}"
  else
    unset TF_VAR_ostemplate
  fi
fi

terraform init -input=false -reconfigure -backend-config=backend.hcl

echo "::group::Terraformer plan (pre-apply)"
set +e
# shellcheck disable=SC2046
terraform plan -input=false -no-color -detailed-exitcode \
  $(tf_parallelism_args) \
  -out=tfplan.terraformer 2>&1 | tee "$OUT"
plan_code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"
if [[ "$plan_code" -eq 1 ]]; then
  echo "::error::Terraformer plan failed for ${PROJECT_NAME} before apply"
  exit 1
fi

/bin/bash "${ROOT}/.github/scripts/tfplan_apply_dry_run.sh" tfplan.terraformer

echo "::group::Terraformer apply"
set +e
# Saved plan already encodes parallelism from the pre-apply plan.
terraform apply -input=false -auto-approve -no-color tfplan.terraformer 2>&1 | tee -a "$OUT"
apply_code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"
if [[ "$apply_code" -ne 0 ]]; then
  echo "::error::Terraformer apply failed for ${PROJECT_NAME} (exit ${apply_code})"
  exit 1
fi

echo "Terraformer apply succeeded for ${PROJECT_NAME}"
exit 0

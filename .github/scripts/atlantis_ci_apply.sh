#!/usr/bin/env bash
# GHA-native Atlantis apply for one project (see atlantis.yaml).
# Modes: MODE=live (spokes). Hub apply is refused.
#
# Env: PROJECT_NAME, PROJECT_DIR, MODE
#      TF_VAR_manage (default true for live apply)
set -euo pipefail

: "${PROJECT_NAME:?}"
: "${PROJECT_DIR:?}"
: "${MODE:?}"

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
INFRA="${ROOT}/${PROJECT_DIR}"
OUT="${ROOT}/${PROJECT_NAME}.atlantis-apply.txt"
cd "$INFRA"

echo "## Atlantis Apply 🚀"
echo "Project: \`${PROJECT_NAME}\`  ·  Dir: \`${PROJECT_DIR}\`  ·  Mode: \`${MODE}\`"
echo

if [[ "$MODE" == "hub" || "$MODE" == "fixture" ]]; then
  echo "::error::Atlantis apply refused for mode=${MODE} (only live spokes are deployable via comment)"
  exit 1
fi

if [[ "$MODE" != "live" ]]; then
  echo "::error::Unknown MODE=${MODE}"
  exit 1
fi

# papita-lab runner defaults for QEMU snippet upload + guest cloud-init SSH.
# shellcheck source=.github/scripts/papita_export_lab_ssh.sh
source "${ROOT}/.github/scripts/papita_export_lab_ssh.sh"

use_chosen_minio_endpoint() {
  local chosen="backend.hcl.chosen-endpoint"
  if [[ -f "$chosen" ]]; then
    TF_VAR_minio_endpoint="$(cat "$chosen")"
    export TF_VAR_minio_endpoint
  fi
}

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

terraform init -input=false -reconfigure -backend-config=backend.hcl

echo "::group::Atlantis plan (pre-apply)"
set +e
# shellcheck disable=SC2046
terraform plan -input=false -no-color -detailed-exitcode \
  $(tf_parallelism_args) \
  -out=tfplan.atlantis 2>&1 | tee "$OUT"
plan_code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"
if [[ "$plan_code" -eq 1 ]]; then
  echo "::error::Atlantis plan failed for ${PROJECT_NAME} before apply"
  exit 1
fi

/bin/bash "${ROOT}/.github/scripts/tfplan_apply_dry_run.sh" tfplan.atlantis

echo "::group::Atlantis apply"
set +e
# Saved plan already encodes parallelism from the pre-apply plan.
terraform apply -input=false -auto-approve -no-color tfplan.atlantis 2>&1 | tee -a "$OUT"
apply_code=${PIPESTATUS[0]}
set -e
echo "::endgroup::"
if [[ "$apply_code" -ne 0 ]]; then
  echo "::error::Atlantis apply failed for ${PROJECT_NAME} (exit ${apply_code})"
  exit 1
fi

echo "Atlantis apply succeeded for ${PROJECT_NAME}"
exit 0

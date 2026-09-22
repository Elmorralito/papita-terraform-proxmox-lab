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

cp -f backend.hcl.example backend.hcl
printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf
export TF_VAR_use_fixture=false
export TF_VAR_use_remote_state=true
export TF_VAR_manage="${TF_VAR_manage:-true}"

terraform init -input=false -reconfigure -backend-config=backend.hcl

echo "::group::Atlantis plan (pre-apply)"
set +e
terraform plan -input=false -no-color -detailed-exitcode -out=tfplan.atlantis 2>&1 | tee "$OUT"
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

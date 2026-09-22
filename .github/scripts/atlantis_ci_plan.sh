#!/usr/bin/env bash
# GHA-native Atlantis autoplan for one project (see atlantis.yaml).
# Modes: MODE=fixture|hub|live
#
# Env: PROJECT_NAME, PROJECT_DIR, MODE, CLIENT_ID (optional for live)
set -euo pipefail

: "${PROJECT_NAME:?}"
: "${PROJECT_DIR:?}"
: "${MODE:?}"

ROOT="${GITHUB_WORKSPACE:-$(pwd)}"
INFRA="${ROOT}/${PROJECT_DIR}"
OUT="${ROOT}/${PROJECT_NAME}.atlantis-plan.txt"
cd "$INFRA"

echo "## Atlantis Plan 🏝"
echo "Project: \`${PROJECT_NAME}\`  ·  Dir: \`${PROJECT_DIR}\`  ·  Mode: \`${MODE}\`"
echo

case "$MODE" in
  fixture)
    terraform init -input=false -backend=false -reconfigure
    set +e
    terraform plan -input=false -no-color -detailed-exitcode \
      -var='use_fixture=true' -var='use_remote_state=false' \
      -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    ;;
  hub)
    cp -f backend.hcl.example backend.hcl
    terraform init -input=false -reconfigure -backend-config=backend.hcl
    set +e
    terraform plan -input=false -no-color -detailed-exitcode -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    ;;
  live)
    cp -f backend.hcl.example backend.hcl
    printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf
    export TF_VAR_use_fixture=false
    export TF_VAR_use_remote_state=true
    export TF_VAR_manage="${TF_VAR_manage:-false}"
    terraform init -input=false -reconfigure -backend-config=backend.hcl
    set +e
    terraform plan -input=false -no-color -detailed-exitcode -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    ;;
  *)
    echo "::error::Unknown MODE=${MODE}"
    exit 1
    ;;
esac

# 0=no-diff, 2=diff — both OK for plan; 1=error
if [[ "$code" -eq 1 ]]; then
  echo "::error::Atlantis plan failed for ${PROJECT_NAME}"
  exit 1
fi

/bin/bash "${ROOT}/.github/scripts/tfplan_apply_dry_run.sh" tfplan.atlantis
echo
echo "Plan exit ${code} (0=no-diff, 2=diff). Apply is not performed by Atlantis CI — use main apply / dispatch-apply."
exit 0

#!/usr/bin/env bash
# GHA-native Atlantis autoplan for one project (see atlantis.yaml).
# Modes: MODE=fixture|hub|live|truenas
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

# papita-lab runner defaults for QEMU snippet upload + guest cloud-init SSH.
# shellcheck source=.github/scripts/papita_export_lab_ssh.sh
source "${ROOT}/.github/scripts/papita_export_lab_ssh.sh"

# Remote-state data sources use TF_VAR_minio_endpoint, not backend.hcl.
use_chosen_minio_endpoint() {
  local chosen="backend.hcl.chosen-endpoint"
  if [[ -f "$chosen" ]]; then
    TF_VAR_minio_endpoint="$(cat "$chosen")"
    export TF_VAR_minio_endpoint
  fi
}

# NFS-backed K8s clones serialize better on shared storage.
tf_parallelism_args() {
  if [[ "$PROJECT_NAME" == "k8s-ha" ]]; then
    printf '%s\n' "-parallelism=1"
  fi
}

case "$MODE" in
  fixture)
    # Terraform ≥1.11: `init -backend=false` against a committed empty
    # `backend "s3" {}` leaves no usable backend metadata, so the next plan
    # fails with "Backend initialization required". Force a disposable local
    # backend for fixture plans (ignored via *.tfstate.ci / ci_backend_override.tf).
    printf '%s\n' \
      'terraform {' \
      '  backend "local" {' \
      '    path = "terraform.tfstate.ci"' \
      '  }' \
      '}' > ci_backend_override.tf
    terraform init -input=false -reconfigure
    set +e
    # shellcheck disable=SC2046
    terraform plan -input=false -no-color -detailed-exitcode \
      -var='use_fixture=true' -var='use_remote_state=false' \
      $(tf_parallelism_args) \
      -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    rm -f ci_backend_override.tf terraform.tfstate.ci terraform.tfstate.ci.backup
    ;;
  hub)
    cp -f backend.hcl.example backend.hcl
    /bin/bash "${ROOT}/.github/scripts/papita_prefer_reachable_minio.sh" backend.hcl
    use_chosen_minio_endpoint
    terraform init -input=false -reconfigure -backend-config=backend.hcl
    set +e
    terraform plan -input=false -no-color -detailed-exitcode -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    ;;
  live)
    papita_export_lab_ssh
    cp -f backend.hcl.example backend.hcl
    /bin/bash "${ROOT}/.github/scripts/papita_prefer_reachable_minio.sh" backend.hcl
    use_chosen_minio_endpoint
    printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf
    export TF_VAR_use_fixture=false
    export TF_VAR_use_remote_state=true
    export TF_VAR_manage="${TF_VAR_manage:-false}"
    terraform init -input=false -reconfigure -backend-config=backend.hcl
    set +e
    # shellcheck disable=SC2046
    terraform plan -input=false -no-color -detailed-exitcode \
      $(tf_parallelism_args) \
      -out=tfplan.atlantis 2>&1 | tee "$OUT"
    code=${PIPESTATUS[0]}
    set -e
    ;;
  truenas)
    # shellcheck source=.github/scripts/papita_export_truenas.sh
    source "${ROOT}/.github/scripts/papita_export_truenas.sh"
    papita_export_truenas --require
    cp -f backend.hcl.example backend.hcl
    /bin/bash "${ROOT}/.github/scripts/papita_prefer_reachable_minio.sh" backend.hcl
    use_chosen_minio_endpoint
    terraform init -input=false -reconfigure -backend-config=backend.hcl
    set +e
    terraform plan -input=false -no-color -detailed-exitcode \
      -var=adopt=true \
      -out=tfplan.atlantis 2>&1 | tee "$OUT"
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
echo "Plan exit ${code} (0=no-diff, 2=diff). Next: comment \`terraformer apply\` or \`atlantis apply\` (use \`atlantis apply\` until the apply parser is on main; or \`merge no apply\` if no TF/IaC)."
exit 0

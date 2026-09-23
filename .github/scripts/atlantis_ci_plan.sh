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

# papita-lab runner defaults for QEMU snippet upload + guest cloud-init SSH.
papita_export_lab_ssh() {
  local pub="${PAPITA_SSH_PUBLIC_KEY_FILE:-${HOME}/.ssh/id_ed25519.pub}"
  local key="${PAPITA_SSH_PRIVATE_KEY_FILE:-${HOME}/.ssh/id_ed25519}"
  if [[ -z "${TF_VAR_ssh_public_key_file:-}" && -r "$pub" ]]; then
    export TF_VAR_ssh_public_key_file="$pub"
  fi
  if [[ -z "${TF_VAR_proxmox_ssh_private_key_file:-}" && -r "$key" ]]; then
    export TF_VAR_proxmox_ssh_private_key_file="$key"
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
    terraform init -input=false -backend=false -reconfigure
    set +e
    # shellcheck disable=SC2046
    terraform plan -input=false -no-color -detailed-exitcode \
      -var='use_fixture=true' -var='use_remote_state=false' \
      $(tf_parallelism_args) \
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
    papita_export_lab_ssh
    cp -f backend.hcl.example backend.hcl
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
echo "Plan exit ${code} (0=no-diff, 2=diff). Next: comment \`atlantis apply\` (or \`merge no apply\` if no TF/IaC)."
exit 0

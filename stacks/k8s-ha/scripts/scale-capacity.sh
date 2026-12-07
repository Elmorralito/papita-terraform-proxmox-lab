#!/usr/bin/env bash
# Automatic capacity scale tied to PVE full 3-node (default) vs energy-save keep-pair fallback.
#
#   scale-out  — WoL offline peers → wait online → Terraform sizing_profile=full (workers 01–02)
#   scale-in   — Terraform sizing_profile=energy-save (worker-01 only, drops worker-02) → optional peer power-off
#
# Gated IaC autoscaling (not Cluster Autoscaler). full runs 1x CP (pve-001) + 2x 20 GiB workers
# on pve-003/pve-004 (expanding to worker-03 when a 4th PVE node joins); energy-save keeps
# worker-01 on pve-003 and destroys worker-02. kubeadm join for new VMs is out of band.
# See docs/K8S-ARCHITECTURE.md.
#
# Usage:
#   ./stacks/k8s-ha/scripts/scale-capacity.sh out              # plan only
#   ./stacks/k8s-ha/scripts/scale-capacity.sh out --apply
#   ./stacks/k8s-ha/scripts/scale-capacity.sh in --apply
#   ./stacks/k8s-ha/scripts/scale-capacity.sh in --apply --power-off-peers
#
# Env (same as live k8s-ha apply):
#   TF_VAR_proxmox_* / PROXMOX_VE_* , MinIO/AWS for state, SSH key paths
#   PAPITA_PROXMOX_LAB  — path to papita-proxmox-lab (default: sibling checkout)
#   PVE_ENTRY           — SSH/WoL entry (default: pve-cluster-endpoint.tailnet.example.ts.net)
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
INFRA="${ROOT}/stacks/k8s-ha/infra"
PREFLIGHT="${ROOT}/stacks/k8s-ha/scripts/preflight-pve-nodes.sh"
PAPITA_PROXMOX_LAB="${PAPITA_PROXMOX_LAB:-$(cd "${ROOT}/../papita-proxmox-lab" 2>/dev/null && pwd || true)}"
PVE_ENTRY="${PVE_ENTRY:-pve-cluster-endpoint.tailnet.example.ts.net}"
WAIT_SECS="${WAIT_SECS:-600}"

ACTION=""
DO_APPLY=0
POWER_OFF=0

usage() {
  sed -n '2,20p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    out | scale-out) ACTION=out; shift ;;
    in | scale-in) ACTION=in; shift ;;
    --apply) DO_APPLY=1; shift ;;
    --power-off-peers) POWER_OFF=1; shift ;;
    --wait)
      WAIT_SECS="${2:-600}"
      shift 2
      ;;
    -h | --help) usage ;;
    *)
      echo "unknown arg: $1" >&2
      usage
      ;;
  esac
done

[[ -n "$ACTION" ]] || usage
[[ -d "$INFRA" ]] || {
  echo "missing infra: $INFRA" >&2
  exit 1
}
[[ -x "$PREFLIGHT" ]] || chmod +x "$PREFLIGHT"

# Prefer live MagicDNS if secrets still point at a dead name.
export PROXMOX_VE_ENDPOINT="${PROXMOX_VE_ENDPOINT:-https://${PVE_ENTRY}:8006}"
case "${PROXMOX_VE_ENDPOINT}" in
  *pve-endpoint-node-oldtimers*)
    export PROXMOX_VE_ENDPOINT="https://${PVE_ENTRY}:8006"
    ;;
esac
export TF_VAR_proxmox_endpoint="${TF_VAR_proxmox_endpoint:-${PROXMOX_VE_ENDPOINT%/}/}"

tf() {
  (
    cd "$INFRA"
    terraform "$@"
  )
}

apply_profile() {
  local profile="$1"
  local plan="tfplan-scale-${profile}"
  echo "terraform plan sizing_profile=${profile} manage=true"
  tf plan -parallelism=1 -input=false -out="$plan" \
    -var="manage=true" \
    -var="use_fixture=true" \
    -var="use_remote_state=false" \
    -var="sizing_profile=${profile}"
  if [[ "$DO_APPLY" -eq 1 ]]; then
    echo "terraform apply ${plan}"
    tf apply -parallelism=1 -input=false "$plan"
  else
    echo "plan only — re-run with --apply to change guest sizes"
  fi
}

wol_peers() {
  if [[ -z "${PAPITA_PROXMOX_LAB}" || ! -x "${PAPITA_PROXMOX_LAB}/deploy/proxmox.sh" ]]; then
    echo "WARN: papita-proxmox-lab not found at PAPITA_PROXMOX_LAB=${PAPITA_PROXMOX_LAB:-unset}; skip WoL" >&2
    return 0
  fi
  echo "WoL via ${PAPITA_PROXMOX_LAB}/deploy/proxmox.sh start-cluster -ip ${PVE_ENTRY}"
  "${PAPITA_PROXMOX_LAB}/deploy/proxmox.sh" start-cluster -ip "$PVE_ENTRY" || true
}

case "$ACTION" in
  out)
    echo "== scale-out: wake peers → full sizing =="
    wol_peers
    "$PREFLIGHT" --require-all --wait "$WAIT_SECS"
    apply_profile full
    ;;
  in)
    echo "== scale-in: energy-save sizing first (avoid overcommit on keep-pair) =="
    # Shrink while peers may still be up so HA migrate/downsize is safer.
    apply_profile energy-save
    if [[ "$POWER_OFF" -eq 1 ]]; then
      if [[ -z "${PAPITA_PROXMOX_LAB}" || ! -x "${PAPITA_PROXMOX_LAB}/deploy/proxmox.sh" ]]; then
        echo "ERROR: --power-off-peers needs papita-proxmox-lab" >&2
        exit 1
      fi
      if [[ "$DO_APPLY" -ne 1 ]]; then
        echo "ERROR: --power-off-peers requires --apply (sizes must shrink before stop)" >&2
        exit 1
      fi
      echo "powering off peer hypervisors (stop-cluster)"
      "${PAPITA_PROXMOX_LAB}/deploy/proxmox.sh" stop-cluster -ip "$PVE_ENTRY"
    else
      echo "peers left online — pass --power-off-peers after --apply to stop them"
    fi
    ;;
esac

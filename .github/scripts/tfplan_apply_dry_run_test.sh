#!/usr/bin/env bash
# Contract tests for tfplan_apply_dry_run.sh plan-level SecOps policy & tag checks.
set -euo pipefail

ROOT=$(cd "$(dirname "$0")/../.." && pwd)
SCRIPT="${ROOT}/.github/scripts/tfplan_apply_dry_run.sh"

tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

fake_tf="${tmpdir}/terraform"
plan_json="${tmpdir}/plan.json"
dummy_plan="${tmpdir}/tfplan"
printf 'dummy\n' >"$dummy_plan"

cat >"$fake_tf" <<EOF
#!/usr/bin/env bash
cat '${plan_json}'
EOF
chmod +x "$fake_tf"

run_case() {
  local name="$1"
  local want_rc="$2"
  local json_body="$3"
  local allow_iam="${4:-0}"
  printf '%s\n' "$json_body" >"$plan_json"
  set +e
  PATH="${tmpdir}:${PATH}" TFPLAN_ALLOW_PVE_IAM="$allow_iam" bash "$SCRIPT" "$dummy_plan" >/dev/null 2>&1
  local got_rc=$?
  set -e
  if [[ "$want_rc" == "0" && "$got_rc" -ne 0 ]]; then
    echo "FAIL ${name}: expected pass (0), got ${got_rc}" >&2
    exit 1
  fi
  if [[ "$want_rc" != "0" && "$got_rc" -eq 0 ]]; then
    echo "FAIL ${name}: expected failure (non-zero), got 0" >&2
    exit 1
  fi
}

# 1. Valid unprivileged LXC passes
run_case "valid-unprivileged-lxc" 0 \
  '{"format_version":"1.2","resource_changes":[{"address":"proxmox_virtual_environment_container.app","type":"proxmox_virtual_environment_container","change":{"actions":["create"],"after":{"vm_id":265,"unprivileged":true,"tags":["env-lab","fw-app"]}}}]}'

# 2. Privileged LXC (unprivileged=false) blocked
run_case "privileged-lxc-blocked" 1 \
  '{"format_version":"1.2","resource_changes":[{"address":"proxmox_virtual_environment_container.bad","type":"proxmox_virtual_environment_container","change":{"actions":["create"],"after":{"vm_id":265,"unprivileged":false}}}]}'

# 3. Reserved infrastructure VMID 100 blocked
run_case "reserved-vmid-100-blocked" 1 \
  '{"format_version":"1.2","resource_changes":[{"address":"proxmox_virtual_environment_vm.bad","type":"proxmox_virtual_environment_vm","change":{"actions":["create"],"after":{"vm_id":100}}}]}'

# 4. data.external blocked via configuration walk even when action is read
run_case "data-external-read-blocked" 1 \
  '{"format_version":"1.2","configuration":{"root_module":{"resources":[{"address":"data.external.pwn","type":"external"}]}},"resource_changes":[{"address":"data.external.pwn","type":"external","change":{"actions":["read"],"after":{}}}]}'

# 5. null_resource blocked
run_case "null-resource-blocked" 1 \
  '{"format_version":"1.2","resource_changes":[{"address":"null_resource.exec","type":"null_resource","change":{"actions":["create"],"after":{}}}]}'

# 6. Proxmox IAM change blocked by default, allowed with explicit opt-in
iam_plan='{"format_version":"1.2","resource_changes":[{"address":"proxmox_virtual_environment_acl.x","type":"proxmox_virtual_environment_acl","change":{"actions":["create"],"after":{}}}]}'
run_case "pve-iam-blocked-by-default" 1 "$iam_plan" 0
run_case "pve-iam-allowed-with-opt-in" 0 "$iam_plan" 1

# 7. Invalid Proxmox tag blocked
run_case "invalid-tag-blocked" 1 \
  '{"format_version":"1.2","resource_changes":[{"address":"proxmox_virtual_environment_container.badtag","type":"proxmox_virtual_environment_container","change":{"actions":["create"],"after":{"vm_id":266,"unprivileged":true,"tags":["env=bad"]}}}]}'

echo "tfplan_apply_dry_run policy tests passed"

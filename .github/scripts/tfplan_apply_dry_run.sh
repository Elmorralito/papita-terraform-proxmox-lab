#!/usr/bin/env bash
# Native analogue of Atmos `terraform apply --dry-run` for a saved planfile.
# Does NOT call providers / apply. Validates the planfile is readable and
# (optionally) scans planned guest tags for Proxmox-safe charset.
#
# Usage:
#   tfplan_apply_dry_run.sh [planfile]
# Env:
#   TFPLAN_SKIP_TAG_SCAN=1  — skip Proxmox tag charset checks
set -euo pipefail

PLANFILE="${1:-tfplan}"
TAG_RE='^[A-Za-z0-9][A-Za-z0-9._-]*$'

if [[ ! -f "$PLANFILE" ]]; then
  echo "::error::apply dry-run: planfile missing: ${PLANFILE}"
  echo "Would-run (blocked): terraform apply -input=false -auto-approve ${PLANFILE}"
  exit 1
fi

if ! command -v terraform >/dev/null 2>&1; then
  echo "::error::apply dry-run: terraform not on PATH"
  exit 1
fi

JSON_OUT="$(mktemp)"
trap 'rm -f "$JSON_OUT"' EXIT

echo "apply dry-run: verifying planfile ${PLANFILE}"
if ! terraform show -json "$PLANFILE" >"$JSON_OUT"; then
  echo "::error::apply dry-run: terraform show -json failed for ${PLANFILE}"
  exit 1
fi

python3 - "$JSON_OUT" "$TAG_RE" "${TFPLAN_SKIP_TAG_SCAN:-0}" "${TFPLAN_ALLOW_PVE_IAM:-0}" <<'PY'
import json, re, sys

path, tag_re_s, skip, allow_pve_iam = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]
tag_re = re.compile(tag_re_s)

with open(path, encoding="utf-8") as f:
    plan = json.load(f)

fmt = plan.get("format_version")
if not fmt:
    raise SystemExit("apply dry-run: plan JSON missing format_version")

RESERVED_VMIDS = {100, 101}
PVE_IAM_TYPES = {
    "proxmox_virtual_environment_acl",
    "proxmox_virtual_environment_role",
    "proxmox_virtual_environment_user",
    "proxmox_virtual_environment_user_token",
}
BLOCKED_RESOURCE_TYPES = {"null_resource", "external"}

rcs = plan.get("resource_changes") or []
creates = updates = deletes = 0
bad_tags: list[str] = []
policy_violations: list[str] = []

# Inspect full configuration tree (catches data.external / null_resource even on read/no-op).
def walk_module_config(mod: dict | None, prefix: str = "") -> None:
    if not isinstance(mod, dict):
        return
    for res in mod.get("resources") or []:
        rtype = res.get("type", "")
        addr = res.get("address", "<unknown>")
        full_addr = f"{prefix}{addr}"
        if rtype in BLOCKED_RESOURCE_TYPES:
            policy_violations.append(
                f"{full_addr}: resource/data type {rtype!r} is disallowed in Terraform configuration"
            )
    for name, call in (mod.get("module_calls") or {}).items():
        if isinstance(call, dict):
            walk_module_config(call.get("module"), f"{prefix}module.{name}.")

walk_module_config((plan.get("configuration") or {}).get("root_module"))

for rc in rcs:
    actions = set(rc.get("change", {}).get("actions") or [])
    if "create" in actions:
        creates += 1
    if "update" in actions:
        updates += 1
    if "delete" in actions:
        deletes += 1

    addr = rc.get("address", "<unknown>")
    rtype = rc.get("type", "")
    if rtype in BLOCKED_RESOURCE_TYPES:
        policy_violations.append(f"{addr}: resource type {rtype!r} is disallowed in planned changes")

    if actions <= {"no-op", "read"}:
        continue

    after = (rc.get("change") or {}).get("after") or {}

    # Plan-level SecOps guardrails (enforce against actual Terraform plan, not just iac.yaml).
    if rtype in PVE_IAM_TYPES and allow_pve_iam != "1":
        policy_violations.append(
            f"{addr}: Proxmox IAM/ACL change ({rtype}) requires explicit TFPLAN_ALLOW_PVE_IAM=1"
        )
    if rtype == "proxmox_virtual_environment_container" and after.get("unprivileged") is False:
        policy_violations.append(f"{addr}: privileged LXC container (unprivileged=false) is disallowed")
    if rtype in ("proxmox_virtual_environment_vm", "proxmox_virtual_environment_container"):
        vmid = after.get("vm_id")
        try:
            vmid_int = int(vmid) if vmid is not None else None
        except (TypeError, ValueError):
            vmid_int = None
        if vmid_int in RESERVED_VMIDS:
            policy_violations.append(f"{addr}: reserved infrastructure VMID {vmid_int} is disallowed")

    if skip == "1":
        continue
    tags = after.get("tags")
    if not isinstance(tags, list):
        continue
    for t in tags:
        if not isinstance(t, str) or not tag_re.match(t):
            bad_tags.append(f"{addr}: {t!r}")

print(
    f"apply dry-run: plan ok (format_version={fmt} "
    f"resource_changes={len(rcs)} create={creates} update={updates} delete={deletes})"
)
if policy_violations:
    print("::error::apply dry-run: plan-level SecOps policy violations:")
    for line in policy_violations:
        print(f"  - {line}")
    raise SystemExit(1)
if bad_tags:
    print("::error::apply dry-run: Proxmox-invalid tags in planned changes "
          "(use alphanumeric / . _ - only; no '='):")
    for line in bad_tags:
        print(f"  - {line}")
    raise SystemExit(1)
PY

echo "Would-run: terraform apply -input=false -auto-approve ${PLANFILE}"
echo "apply dry-run: ok (no provider mutations)"

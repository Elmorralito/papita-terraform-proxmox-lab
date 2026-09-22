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

python3 - "$JSON_OUT" "$TAG_RE" "${TFPLAN_SKIP_TAG_SCAN:-0}" <<'PY'
import json, re, sys

path, tag_re_s, skip = sys.argv[1], sys.argv[2], sys.argv[3]
tag_re = re.compile(tag_re_s)

with open(path, encoding="utf-8") as f:
    plan = json.load(f)

fmt = plan.get("format_version")
if not fmt:
    raise SystemExit("apply dry-run: plan JSON missing format_version")

rcs = plan.get("resource_changes") or []
creates = updates = deletes = 0
bad_tags: list[str] = []

for rc in rcs:
    actions = set(rc.get("change", {}).get("actions") or [])
    if "create" in actions:
        creates += 1
    if "update" in actions:
        updates += 1
    if "delete" in actions:
        deletes += 1

    if skip == "1":
        continue
    if actions <= {"no-op", "read"}:
        continue

    after = (rc.get("change") or {}).get("after") or {}
    tags = after.get("tags")
    if not isinstance(tags, list):
        continue
    addr = rc.get("address", "<unknown>")
    for t in tags:
        if not isinstance(t, str) or not tag_re.match(t):
            bad_tags.append(f"{addr}: {t!r}")

print(
    f"apply dry-run: plan ok (format_version={fmt} "
    f"resource_changes={len(rcs)} create={creates} update={updates} delete={deletes})"
)
if bad_tags:
    print("::error::apply dry-run: Proxmox-invalid tags in planned changes "
          "(use alphanumeric / . _ - only; no '='):")
    for line in bad_tags:
        print(f"  - {line}")
    raise SystemExit(1)
PY

echo "Would-run: terraform apply -input=false -auto-approve ${PLANFILE}"
echo "apply dry-run: ok (no provider mutations)"

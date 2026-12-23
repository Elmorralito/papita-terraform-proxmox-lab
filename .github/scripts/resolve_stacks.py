#!/usr/bin/env python3
"""Resolve which in-hub Terraform stacks to validate/plan/apply.

Reads connectors/stacks.registry.yaml (+ optional clients.registry.yaml for live/apply).
Prints GitHub Actions outputs (or JSON with --json).

Usage:
  resolve_stacks.py [--event EVENT] [--base SHA] [--head SHA] [--all] [--json]
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
STACKS_PATH = ROOT / "connectors" / "stacks.registry.yaml"
CLIENTS_PATH = ROOT / "connectors" / "clients.registry.yaml"


def load_yaml(path: Path) -> dict:
    try:
        import yaml
    except ImportError as e:
        raise SystemExit("PyYAML required: pip install pyyaml") from e
    return yaml.safe_load(path.read_text()) or {}


def git_changed(base: str, head: str) -> list[str]:
    r = subprocess.run(
        ["git", "diff", "--name-only", "--diff-filter=ACDMR", base, head],
        cwd=ROOT,
        capture_output=True,
        text=True,
        check=False,
    )
    if r.returncode != 0:
        return []
    return [ln.strip() for ln in r.stdout.splitlines() if ln.strip()]


def as_bool(v, default: bool = False) -> bool:
    if v is None:
        return default
    if isinstance(v, bool):
        return v
    return str(v).lower() in ("1", "true", "yes")


def stack_matches(stack: dict, changed: list[str]) -> bool:
    prefixes = stack.get("paths") or []
    if not prefixes:
        return False
    for f in changed:
        for p in prefixes:
            if f == p.rstrip("/") or f.startswith(p if p.endswith("/") else p + "/"):
                return True
            # also match exact file under prefix without trailing slash
            if not p.endswith("/") and (f == p or f.startswith(p + "/")):
                return True
    return False


def any_tf(changed: list[str]) -> bool:
    """True only for stack HCL that should validate and plan.

    *.tftpl is a templatefile input, but selecting on it would live-plan
    k8s-ha (modules/k8s-control-plane and modules/k8s-worker-pool are stack
    path prefixes) and aws-edge (Cognito). Those templates stay out of tf=true.
    """
    return any(f.endswith(".tf") or f.endswith(".terraform.lock.hcl") for f in changed)


def raw_iac_touched(changed: list[str]) -> bool:
    """True when merge-no-apply would refuse, without selecting any stack.

    Shares raw_terraform_paths with terraformer_resolve so the gate comment and
    the apply workflow agree. A true result must not set tf=true.
    """
    script_dir = str(Path(__file__).resolve().parent)
    if script_dir not in sys.path:
        sys.path.insert(0, script_dir)
    from terraformer_resolve import raw_terraform_paths

    return bool(raw_terraform_paths(changed))


def enrich_from_clients(stack_id: str, stack: dict, clients: dict) -> dict:
    cid = stack.get("client_id") or stack_id
    entry = (clients.get("clients") or {}).get(cid) or {}
    env = entry.get("env") or stack.get("env") or "lab"
    out = {
        "id": stack_id,
        "client_id": cid,
        "working_directory": stack.get("working_directory")
        or entry.get("working_directory")
        or "infra",
        "manifest": stack.get("manifest")
        or entry.get("manifest")
        or ".papita/iac.yaml",
        "kind": stack.get("kind") or "spoke",
        "guest_kind": (entry.get("guest_kind") or "qemu").lower(),
        "ostemplate": str(entry.get("ostemplate") or ""),
        "clone_vmid": str(entry.get("clone_vmid") or ""),
        "oci_self_pull": as_bool(entry.get("oci_self_pull"), False),
        "manage": as_bool(entry.get("apply_manage"), False),
        "env_name": env,
        "fixture": as_bool(stack.get("fixture"), False),
        "live": as_bool(stack.get("live"), False),
        "hub_plan": as_bool(stack.get("hub_plan"), False),
        "apply_on_main": as_bool(stack.get("apply_on_main"), False),
        "sandbox_apply_on_pr": as_bool(stack.get("sandbox_apply_on_pr"), False),
        # Production state key in AWS S3 (sandbox inserts /pr-<N>/ before filename).
        "state_key": str(
            stack.get("state_key")
            or entry.get("state_key")
            or f"clients/{cid}/{env}/terraform.tfstate"
        ),
    }
    return out


def to_matrix_row(s: dict) -> dict:
    """Flatten booleans to strings for GHA matrix + reusable-iac inputs."""
    return {
        "id": s["id"],
        "client_id": s["client_id"],
        "working_directory": s["working_directory"],
        "manifest": s["manifest"],
        "kind": s["kind"],
        "guest_kind": s["guest_kind"],
        "ostemplate": s["ostemplate"],
        "clone_vmid": s["clone_vmid"],
        "oci_self_pull": "true" if s["oci_self_pull"] else "false",
        "manage": "true" if s["manage"] else "false",
        "env_name": s["env_name"],
        "state_key": s["state_key"],
        "sandbox_apply_on_pr": "true" if s["sandbox_apply_on_pr"] else "false",
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--event", default=os.environ.get("GITHUB_EVENT_NAME", ""))
    ap.add_argument("--base", default="")
    ap.add_argument("--head", default="")
    ap.add_argument("--all", action="store_true", help="Select every stack")
    ap.add_argument("--json", action="store_true", help="Print one JSON object to stdout")
    args = ap.parse_args()

    stacks_doc = load_yaml(STACKS_PATH)
    clients_doc = load_yaml(CLIENTS_PATH) if CLIENTS_PATH.exists() else {}
    raw_stacks: dict = stacks_doc.get("stacks") or {}

    select_all = args.all or args.event == "workflow_dispatch"
    changed: list[str] = []
    if not select_all:
        if not args.base or not args.head:
            print(
                "::error::--base and --head required unless --all / workflow_dispatch",
                file=sys.stderr,
            )
            return 1
        if args.base == "0000000000000000000000000000000000000000":
            select_all = True
        else:
            changed = git_changed(args.base, args.head)

    tf_changed = select_all or any_tf(changed)
    # Template/module paths block `merge no apply` but must not select stacks.
    raw_iac = (not select_all) and raw_iac_touched(changed)

    selected: list[dict] = []
    for sid, stack in raw_stacks.items():
        if select_all or (tf_changed and stack_matches(stack, changed)):
            selected.append(enrich_from_clients(sid, stack, clients_doc))

    # Shared module edits with no stack path hit: still run hub validate/plan if any .tf changed
    if tf_changed and not selected and not select_all:
        if "hub-lab" in raw_stacks:
            selected.append(enrich_from_clients("hub-lab", raw_stacks["hub-lab"], clients_doc))

    validate = [to_matrix_row(s) for s in selected]
    fixture = [to_matrix_row(s) for s in selected if s["fixture"]]
    hub = [to_matrix_row(s) for s in selected if s["hub_plan"]]
    live = [to_matrix_row(s) for s in selected if s["live"]]
    apply = [to_matrix_row(s) for s in selected if s["apply_on_main"]]
    # Sandbox candidates: opt-in spokes with live Proxmox (workflow gates to pull_request).
    sandbox = [
        to_matrix_row(s)
        for s in selected
        if s["sandbox_apply_on_pr"] and s["live"] and s["kind"] != "hub"
    ]

    result = {
        "tf": "true" if tf_changed else "false",
        "raw_iac": "true" if raw_iac else "false",
        "stack_ids": ",".join(s["id"] for s in selected) or "",
        "validate_matrix": validate,
        "fixture_matrix": fixture,
        "hub_matrix": hub,
        "live_matrix": live,
        "apply_matrix": apply,
        "sandbox_matrix": sandbox,
        "validate_count": str(len(validate)),
        "fixture_count": str(len(fixture)),
        "hub_count": str(len(hub)),
        "live_count": str(len(live)),
        "apply_count": str(len(apply)),
        "sandbox_count": str(len(sandbox)),
    }

    if args.json:
        print(json.dumps(result, indent=2))
        return 0

    # GitHub Actions multiline-safe: matrices as single-line JSON
    gh = os.environ.get("GITHUB_OUTPUT")
    lines = [
        f"tf={result['tf']}",
        f"raw_iac={result['raw_iac']}",
        f"stack_ids={result['stack_ids']}",
        f"validate_count={result['validate_count']}",
        f"fixture_count={result['fixture_count']}",
        f"hub_count={result['hub_count']}",
        f"live_count={result['live_count']}",
        f"apply_count={result['apply_count']}",
        f"sandbox_count={result['sandbox_count']}",
        f"validate_matrix={json.dumps(validate, separators=(',', ':'))}",
        f"fixture_matrix={json.dumps(fixture, separators=(',', ':'))}",
        f"hub_matrix={json.dumps(hub, separators=(',', ':'))}",
        f"live_matrix={json.dumps(live, separators=(',', ':'))}",
        f"apply_matrix={json.dumps(apply, separators=(',', ':'))}",
        f"sandbox_matrix={json.dumps(sandbox, separators=(',', ':'))}",
    ]
    text = "\n".join(lines) + "\n"
    if gh:
        Path(gh).open("a").write(text)
    print(text, end="")
    print(
        f"Resolved tf={result['tf']} raw_iac={result['raw_iac']} "
        f"stacks={result['stack_ids'] or '-'} "
        f"validate={result['validate_count']} fixture={result['fixture_count']} "
        f"hub={result['hub_count']} live={result['live_count']} apply={result['apply_count']} "
        f"sandbox={result['sandbox_count']}",
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

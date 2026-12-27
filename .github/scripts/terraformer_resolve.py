#!/usr/bin/env python3
"""Resolve Terraformer projects that should autoplan for a PR diff.

Reads terraformer.yaml and prints GitHub Actions outputs:
  matrix  — JSON array of {name,dir,workflow,mode,terraform_version,manage}
  count   — number of projects to plan

manage is the registry apply_manage for the project (connectors/clients.registry.yaml),
"true" when the project has no registry entry.

mode is derived from workflow name:
  papita-hub / papita-aws-* → hub (AWS S3 state; needs AWS creds, no use_fixture vars)
  papita-spoke-live         → live (AWS S3 state + Proxmox, self-hosted)
  papita-truenas            → truenas (AWS S3 state + TrueNAS API, self-hosted)
  anything else             → fixture (ubuntu; Proxmox spoke fixture vars)

Usage:
  terraformer_resolve.py --base SHA --head SHA
  terraformer_resolve.py --all
"""

from __future__ import annotations

import argparse
import json
import os
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
TERRAFORMER_PATH = ROOT / "terraformer.yaml"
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


def mode_for_workflow(workflow: str) -> str:
    if workflow == "papita-hub" or workflow.startswith("papita-aws-"):
        return "hub"
    if workflow == "papita-spoke-live":
        return "live"
    if workflow == "papita-truenas":
        return "truenas"
    return "fixture"


def _strip_dot_slash(s: str) -> str:
    """Remove leading ./ segments only (not every leading '.' via str.lstrip)."""
    while s.startswith("./"):
        s = s[2:]
    return s


def path_matches(pattern: str, rel_from_project: str) -> bool:
    """Minimal .dockerignore-style match for Terraformer when_modified."""
    from fnmatch import fnmatch

    p = _strip_dot_slash(pattern)
    cand = _strip_dot_slash(rel_from_project)
    # relpath() yields ../… for files outside the project dir. Project-local
    # patterns like "*.tf" must not match those via basename (that would plan
    # every Terraformer project on any .tf change elsewhere in the repo).
    # NOTE: never use str.lstrip("./") — that strips all leading '.'/'/' chars
    # and turns "../../../modules/x.tf" into "modules/x.tf".
    outside = cand.startswith("../")
    if outside and not p.startswith("../"):
        return False
    if p.endswith("/**") or "/**/" in p or p.endswith("/**/*.tf"):
        # fnmatch does not treat ** specially; approximate with recursive globs
        return fnmatch(cand, p.replace("**/", "*")) or fnmatch(cand, p)
    return fnmatch(cand, p) or (not outside and fnmatch(Path(cand).name, p))


def project_modified(project: dict, changed: list[str], select_all: bool) -> bool:
    if select_all:
        return True
    auto = project.get("autoplan") or {}
    if not auto.get("enabled", True):
        return False
    patterns = auto.get("when_modified") or ["*.tf", "*.tfvars", ".terraform.lock.hcl"]
    proj_dir = Path(project["dir"])
    for f in changed:
        fp = Path(f)
        try:
            rel = fp.relative_to(proj_dir).as_posix()
        except ValueError:
            # File outside project dir — still check patterns that escape (../modules/...)
            rel = os.path.relpath(fp, proj_dir).replace(os.sep, "/")
        for pat in patterns:
            if path_matches(pat, rel):
                return True
    return False


def raw_terraform_paths(changed: list[str]) -> list[str]:
    """Safety-net paths that imply Terraform/IaC even outside Terraformer when_modified."""
    hits: list[str] = []
    for f in changed:
        name = Path(f).name
        if (
            f.endswith((".tf", ".tfvars", ".tf.json"))
            or name == ".terraform.lock.hcl"
            or f.startswith("modules/")
            or f.startswith("envs/")
            or "/infra/" in f
            or f.endswith(".papita/iac.yaml")
            or "/.papita/iac.yaml" in f
        ):
            hits.append(f)
    return hits


def manage_for_project(name: str, clients: dict) -> str:
    entry = clients.get(name)
    if not isinstance(entry, dict) or "apply_manage" not in entry:
        return "true"
    value = entry["apply_manage"]
    if isinstance(value, bool):
        return "true" if value else "false"
    return "true" if str(value).lower() in ("1", "true", "yes") else "false"


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="")
    ap.add_argument("--head", default="")
    ap.add_argument("--all", action="store_true")
    ap.add_argument(
        "--applyable-only",
        action="store_true",
        help="Only include applyable projects (live spokes and TrueNAS) suitable for terraformer apply",
    )
    ap.add_argument(
        "--require-no-terraform",
        action="store_true",
        help=(
            "Exit 1 if the diff touches any Terraformer project (hub or live) or raw "
            "Terraform/IaC paths — used to gate `merge no apply`"
        ),
    )
    ap.add_argument("--json", action="store_true")
    args = ap.parse_args()

    doc = load_yaml(TERRAFORMER_PATH)
    projects = doc.get("projects") or []
    clients = (load_yaml(CLIENTS_PATH) if CLIENTS_PATH.exists() else {}).get("clients") or {}
    select_all = args.all
    changed: list[str] = []
    if not select_all:
        if not args.base or not args.head:
            print("::error::--base and --head required unless --all", file=sys.stderr)
            return 1
        if args.base == "0000000000000000000000000000000000000000":
            select_all = True
        else:
            changed = git_changed(args.base, args.head)

    matrix = []
    for p in projects:
        if not project_modified(p, changed, select_all):
            continue
        workflow = p.get("workflow") or "default"
        mode = mode_for_workflow(workflow)
        if args.applyable_only and mode not in ("live", "truenas"):
            continue
        matrix.append(
            {
                "name": p["name"],
                "dir": p["dir"],
                "workflow": workflow,
                "mode": mode,
                "terraform_version": str(p.get("terraform_version") or "1.11.4").lstrip("v"),
                "manage": manage_for_project(p["name"], clients),
            }
        )

    raw_hits = [] if select_all else raw_terraform_paths(changed)
    terraform_touch = bool(matrix) or bool(raw_hits)

    if args.require_no_terraform:
        # For merge-no-apply: any Terraformer match (ignore applyable filter) + raw paths.
        all_projects = []
        for p in projects:
            if not project_modified(p, changed, select_all):
                continue
            all_projects.append(p["name"])
        if all_projects or raw_hits:
            names = ",".join(all_projects) if all_projects else "(none)"
            raw = ",".join(raw_hits[:20]) if raw_hits else "(none)"
            print(
                "::error::Terraform/IaC changes detected — use `terraformer apply`, "
                f"not `merge no apply`. projects={names} raw={raw}",
                file=sys.stderr,
            )
            return 1
        print("No Terraform/IaC touch — merge no apply allowed", file=sys.stderr)

    result = {
        "matrix": matrix,
        "count": str(len(matrix)),
        "terraform_touch": "true" if terraform_touch else "false",
    }
    if args.json:
        print(json.dumps(result, indent=2))
        return 0

    gh = os.environ.get("GITHUB_OUTPUT")
    line_matrix = json.dumps(matrix, separators=(",", ":"))
    text = (
        f"count={result['count']}\n"
        f"matrix={line_matrix}\n"
        f"terraform_touch={result['terraform_touch']}\n"
    )
    if gh:
        Path(gh).open("a").write(text)
    print(text, end="")
    print(
        f"Terraformer autoplan projects={result['count']}: "
        + ",".join(m["name"] for m in matrix),
        file=sys.stderr,
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

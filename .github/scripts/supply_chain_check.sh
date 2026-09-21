#!/usr/bin/env bash
# Validate project metadata and audit installed tooling dependencies (uv).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "${ROOT}"

log() {
  printf '%s %s\n' "$1" "$2"
}

if ! command -v uv >/dev/null 2>&1; then
  log "ERROR" "uv is required on PATH (install: https://docs.astral.sh/uv/)"
  exit 1
fi

log "INFO" "Checking uv.lock is up to date with pyproject.toml..."
uv lock --check

log "INFO" "Validating pyproject.toml metadata..."
uv run python - <<'PY'
from pathlib import Path
import tomllib

root = tomllib.loads(Path("pyproject.toml").read_text(encoding="utf-8"))
name = root["project"]["name"]
if name != "papita-terraform-proxmox-lab":
    raise SystemExit(f"unexpected project name: {name}")

requires = root["project"].get("requires-python", "")
if "3.14" not in requires:
    raise SystemExit(f"expected requires-python to pin 3.14.x, got: {requires!r}")

uv_cfg = root.get("tool", {}).get("uv", {})
if uv_cfg.get("package") is not False:
    raise SystemExit("expected tool.uv.package = false for this tooling-only root")

print(f"ok: project={name} requires-python={requires} package=false")
PY

log "INFO" "Syncing locked environment..."
uv sync --frozen

log "INFO" "Auditing installed dependencies..."
# Ephemeral tool — not a project runtime dependency.
uvx pip-audit --desc on

log "INFO" "Supply chain checks completed."

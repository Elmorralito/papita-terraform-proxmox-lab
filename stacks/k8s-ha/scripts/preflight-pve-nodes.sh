#!/usr/bin/env bash
# Gate k8s-ha Terraform apply / worker scale-out on Proxmox node online status.
#
# Usage:
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --require-all
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --nodes pve-003,pve-004
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --skip-nodes pve-003
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --wait 300
#
# Credentials (first match; never printed):
#   1) PROXMOX_VE_ENDPOINT + PROXMOX_VE_API_TOKEN
#   2) PVE_HOST + PVE_USER + PVE_TOKEN_ID + PVE_TOKEN_SECRET
#   3) "${CURSOR_HOME:-$HOME/.cursor}/mcp.json" → mcpServers.proxmox-ve-mcp|proxmox-ve.env
#
# Exit 0 when every required node is online; 1 otherwise.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
FIXTURE="${ROOT}/stacks/k8s-ha/infra/spoke_contract.fixture.json"
MODE="placement"
WAIT_SECS=0
EXPLICIT_CSV=""
SKIP_CSV=""

usage() {
  sed -n '2,16p' "$0" | sed 's/^# \{0,1\}//'
  exit 2
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --require-all) MODE="all"; shift ;;
    --require-placement) MODE="placement"; shift ;;
    --nodes)
      MODE="explicit"
      EXPLICIT_CSV="${2:-}"
      shift 2
      ;;
    --skip-nodes)
      SKIP_CSV="${2:-}"
      shift 2
      ;;
    --wait)
      WAIT_SECS="${2:-0}"
      shift 2
      ;;
    -h | --help) usage ;;
    *)
      echo "unknown arg: $1" >&2
      usage
      ;;
  esac
done

command -v python3 >/dev/null || {
  echo "python3 required" >&2
  exit 1
}
command -v curl >/dev/null || {
  echo "curl required" >&2
  exit 1
}
[[ -f "$FIXTURE" ]] || {
  echo "missing fixture: $FIXTURE" >&2
  exit 1
}

CREDS_FILE="$(mktemp)"
trap 'rm -f "$CREDS_FILE"' EXIT

if ! MCP_JSON="${MCP_JSON:-}" CURSOR_HOME="${CURSOR_HOME:-}" python3 - "$CREDS_FILE" <<'PY'
import json, os, sys
from pathlib import Path

out = Path(sys.argv[1])

def write(endpoint: str, token: str) -> None:
    out.write_text(json.dumps({"endpoint": endpoint.rstrip("/"), "token": token}))

endpoint = (os.environ.get("PROXMOX_VE_ENDPOINT") or "").strip()
token = (os.environ.get("PROXMOX_VE_API_TOKEN") or "").strip()
if endpoint and token:
    if "://" not in endpoint:
        endpoint = f"https://{endpoint}:8006"
    write(endpoint, token)
    raise SystemExit(0)

host = (os.environ.get("PVE_HOST") or "").strip()
user = (os.environ.get("PVE_USER") or "").strip()
tid = (os.environ.get("PVE_TOKEN_ID") or "").strip()
secret = (os.environ.get("PVE_TOKEN_SECRET") or "").strip()
port = (os.environ.get("PVE_PORT") or "8006").strip()
if host and user and tid and secret:
    if "!" in tid:
        tid = tid.split("!", 1)[-1]
    write(f"https://{host}:{port}", f"{user}!{tid}={secret}")
    raise SystemExit(0)

cursor_home = os.environ.get("CURSOR_HOME") or str(Path.home() / ".cursor")
mcp_path = Path(os.environ.get("MCP_JSON") or Path(cursor_home) / "mcp.json")
if mcp_path.is_file():
    data = json.loads(mcp_path.read_text())
    servers = data.get("mcpServers") or {}
    env = {}
    for key in ("proxmox-ve-mcp", "proxmox-ve", "user-proxmox-ve-mcp"):
        cand = (servers.get(key) or {}).get("env") or {}
        if cand.get("PVE_HOST") and cand.get("PVE_TOKEN_SECRET"):
            env = cand
            break
    host = (env.get("PVE_HOST") or "").strip()
    user = (env.get("PVE_USER") or "").strip()
    tid = (env.get("PVE_TOKEN_ID") or "").strip()
    secret = (env.get("PVE_TOKEN_SECRET") or "").strip()
    port = (env.get("PVE_PORT") or "8006").strip()
    if host and user and tid and secret:
        if "!" in tid:
            tid = tid.split("!", 1)[-1]
        write(f"https://{host}:{port}", f"{user}!{tid}={secret}")
        raise SystemExit(0)

print("preflight: no Proxmox credentials (PROXMOX_VE_* / PVE_* / mcp.json)", file=sys.stderr)
raise SystemExit(1)
PY
then
  exit 1
fi

PREFLIGHT_PVE_ENDPOINT="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["endpoint"])' "$CREDS_FILE")"
PREFLIGHT_PVE_TOKEN="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "$CREDS_FILE")"

required_nodes_json="$(
  MODE="$MODE" FIXTURE="$FIXTURE" EXPLICIT_CSV="$EXPLICIT_CSV" SKIP_CSV="$SKIP_CSV" python3 - <<'PY'
import json, os
from pathlib import Path

mode = os.environ["MODE"]
lab = json.loads(Path(os.environ["FIXTURE"]).read_text())
explicit = [x.strip() for x in os.environ.get("EXPLICIT_CSV", "").split(",") if x.strip()]
skip = {x.strip() for x in os.environ.get("SKIP_CSV", "").split(",") if x.strip()}

if mode == "all":
    nodes = sorted(lab["nodes"].keys())
elif mode == "explicit":
    nodes = sorted(set(explicit))
else:
    k8s = lab.get("k8s") or {}
    # Match Terraform placement: CP pinned to entry_node when single-CP;
    # workers spread across keeper-free nodes (omitting pve-001 / entry_node).
    ring = sorted(lab["nodes"])
    entry_node = lab.get("entry_node") or ("pve-001" if "pve-001" in ring else (ring[0] if ring else ""))
    worker_ring = [n for n in ring if n != entry_node] or ring
    nodes = set()
    for group in ("load_balancers", "control_planes", "workers"):
        guests = k8s.get(group) or {}
        if group == "control_planes" and len(guests) == 1 and entry_node:
            nodes.add(entry_node)
            continue
        active_ring = worker_ring if group == "workers" else ring
        for idx, _name in enumerate(sorted(guests)):
            if active_ring:
                nodes.add(active_ring[idx % len(active_ring)])
    nodes = sorted(nodes)

if skip:
    skipped = sorted(n for n in nodes if n in skip)
    nodes = [n for n in nodes if n not in skip]
    if skipped:
        print(f"preflight: skipping nodes: {', '.join(skipped)}", file=__import__("sys").stderr)

print(json.dumps(nodes))
PY
)"

check_once() {
  local body
  # -k only if VERIFY false; default verify TLS
  local curl_opts=(-fsS --max-time 30)
  if [[ "${PVE_VERIFY_SSL:-true}" == "false" ]]; then
    curl_opts+=(-k)
  fi
  body="$(
    curl "${curl_opts[@]}" \
      -H "Authorization: PVEAPIToken=${PREFLIGHT_PVE_TOKEN}" \
      "${PREFLIGHT_PVE_ENDPOINT}/api2/json/nodes" || true
  )"
  if [[ -z "$body" ]]; then
    echo "preflight: failed to GET ${PREFLIGHT_PVE_ENDPOINT}/api2/json/nodes" >&2
    return 1
  fi

  REQUIRED_JSON="$required_nodes_json" python3 - "$body" <<'PY'
import json, os, sys

payload = json.loads(sys.argv[1])
required = json.loads(os.environ["REQUIRED_JSON"])
rows = payload.get("data") or []
by_name = {r.get("node"): r for r in rows if r.get("node")}

print(f"{'node':12} {'status':10} required")
print("-" * 36)
missing = []
for name in required:
    row = by_name.get(name) or {}
    status = (row.get("status") or "missing").lower()
    print(f"{name:12} {status:10} yes")
    if status != "online":
        missing.append(name)

online = sorted(n for n, r in by_name.items() if (r.get("status") or "").lower() == "online")
offline = sorted(n for n, r in by_name.items() if (r.get("status") or "").lower() != "online")
print(f"online={','.join(online) or '-'} offline={','.join(offline) or '-'}")
if missing:
    print(f"FAIL: not online: {', '.join(missing)}", file=sys.stderr)
    sys.exit(1)
print("OK: all required PVE nodes are online")
PY
}

deadline=$((SECONDS + WAIT_SECS))
attempt=0
while true; do
  attempt=$((attempt + 1))
  if check_once; then
    exit 0
  fi
  if [[ "$WAIT_SECS" -le 0 ]] || [[ "$SECONDS" -ge "$deadline" ]]; then
    if [[ "$WAIT_SECS" -gt 0 ]]; then
      echo "preflight: timed out after ${WAIT_SECS}s (${attempt} attempts)" >&2
    fi
    echo "hint: wake peers via papita-proxmox-lab: ./deploy/proxmox.sh start-cluster" >&2
    exit 1
  fi
  echo "preflight: waiting for nodes… (attempt ${attempt})" >&2
  sleep 15
done

#!/usr/bin/env bash
# Idempotent merge of tailscale-service-channel.hujson into the live tailnet ACL.
# Preserves existing grants/ssh/autoApprovers; only adds missing tagOwners, grants,
# hosts, tests, and sshTests from the fragment.
#
# Usage (from repo root or this directory):
#   export TAILSCALE_API_KEY='tskey-api-…'   # or source papita-proxmox-lab/.env
#   export TAILSCALE_TAILNET='tailnet.example.ts.net'
#   ./merge-service-channel-acl.sh
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
FRAGMENT="${SCRIPT_DIR}/tailscale-service-channel.hujson"

: "${TAILSCALE_API_KEY:?Set TAILSCALE_API_KEY (tskey-api-…)}"
: "${TAILSCALE_TAILNET:=tailnet.example.ts.net}"

if [[ ! "$TAILSCALE_API_KEY" =~ ^tskey-api- ]] || [[ "$TAILSCALE_API_KEY" == *REPLACE* ]]; then
  echo "ERROR: TAILSCALE_API_KEY looks like a placeholder. Create one at" >&2
  echo "  https://login.tailscale.com/admin/settings/keys" >&2
  exit 2
fi

TMP_CUR="$(mktemp)"
TMP_MERGED="$(mktemp)"
trap 'rm -f "$TMP_CUR" "$TMP_MERGED"' EXIT

curl -fsS -u "${TAILSCALE_API_KEY}:" \
  "https://api.tailscale.com/api/v2/tailnet/${TAILSCALE_TAILNET}/acl" \
  -o "$TMP_CUR"

python3 - "$TMP_CUR" "$FRAGMENT" "$TMP_MERGED" <<'PY'
import json, re, sys
from pathlib import Path

def strip_hujson(text: str) -> str:
    out, i, n, in_str, esc = [], 0, len(text), False, False
    while i < n:
        c = text[i]
        if in_str:
            out.append(c)
            if esc:
                esc = False
            elif c == "\\":
                esc = True
            elif c == '"':
                in_str = False
            i += 1
            continue
        if c == '"':
            in_str = True
            out.append(c)
            i += 1
            continue
        if c == "/" and i + 1 < n and text[i + 1] == "/":
            while i < n and text[i] != "\n":
                i += 1
            continue
        out.append(c)
        i += 1
    return re.sub(r",\s*([}\]])", r"\1", "".join(out))

def load(path: Path):
    raw = path.read_text()
    try:
        return json.loads(raw)
    except json.JSONDecodeError:
        return json.loads(strip_hujson(raw))

cur_path, frag_path, out_path = map(Path, sys.argv[1:4])
acl, frag = load(cur_path), load(frag_path)

tag_owners = acl.setdefault("tagOwners", {})
for tag, owners in frag.get("tagOwners", {}).items():
    if tag not in tag_owners:
        tag_owners[tag] = owners
        print(f"+ tagOwners[{tag}]")
    else:
        print(f"= tagOwners[{tag}] already present")

def gkey(g):
    return (tuple(g.get("src") or []), tuple(g.get("dst") or []), tuple(g.get("ip") or []))

grants = acl.setdefault("grants", [])
have = {gkey(g) for g in grants}
for g in frag.get("grants", []):
    if gkey(g) in have:
        print("= grant already present")
    else:
        grants.append(g)
        print("+ grant", g)

hosts = acl.setdefault("hosts", {})
for name, ip in frag.get("hosts", {}).items():
    if name not in hosts:
        hosts[name] = ip
        print(f"+ hosts[{name}]={ip}")
    elif hosts[name] != ip:
        print(f"! hosts[{name}] conflict live={hosts[name]} frag={ip} (keeping live)")

def tkey(t):
    return json.dumps(t, sort_keys=True)

for field in ("tests", "sshTests"):
    live = acl.setdefault(field, [])
    have_t = {tkey(t) for t in live}
    for t in frag.get(field, []):
        # Personal tailnet rejects some autogroup srcs in tests/sshTests.
        src = t.get("src")
        if field == "tests" and src == "autogroup:member":
            print(f"skip {field}: autogroup:member not valid here")
            continue
        if field == "sshTests" and isinstance(src, str) and src.startswith("autogroup:"):
            print(f"skip {field}: {src} not allowed as sshTests src")
            continue
        if field == "sshTests" and src == "group:admins":
            print(f"skip {field}: group:admins missing; use tagged srcs only")
            continue
        if tkey(t) in have_t:
            print(f"= {field} entry already present")
        else:
            live.append(t)
            print(f"+ {field} entry")

# Never wipe existing ssh / autoApprovers from an empty fragment
acl.setdefault("autoApprovers", {}).setdefault("routes", {})

out_path.write_text(json.dumps(acl, indent=2) + "\n")
print(
    f"merged: grants={len(acl.get('grants', []))} "
    f"tests={len(acl.get('tests', []))} sshTests={len(acl.get('sshTests', []))}"
)
PY

HTTP="$(curl -sS -o /tmp/ts-acl-post.out -w '%{http_code}' -X POST \
  -u "${TAILSCALE_API_KEY}:" \
  -H 'Content-Type: application/json' \
  --data-binary @"$TMP_MERGED" \
  "https://api.tailscale.com/api/v2/tailnet/${TAILSCALE_TAILNET}/acl")"

echo "POST_HTTP=$HTTP"
if [[ "$HTTP" -lt 200 || "$HTTP" -ge 300 ]]; then
  echo "POST failed:" >&2
  head -c 4000 /tmp/ts-acl-post.out >&2 || true
  echo >&2
  exit 1
fi

python3 - "$TMP_MERGED" <<'PY'
import json, sys
from pathlib import Path

raw = Path("/tmp/ts-acl-post.out").read_text().strip()
try:
    acl = json.loads(raw) if raw.startswith("{") else json.loads(Path(sys.argv[1]).read_text())
except Exception as e:
    raise SystemExit(f"unexpected ACL POST response: {e}") from e

need = ["tag:aws-edge", "tag:k8s-public-gw", "tag:edge-gw", "tag:k8s-operator", "tag:k8s"]
to = acl.get("tagOwners", {})
missing = [t for t in need if t not in to]
svc = [
    g
    for g in acl.get("grants", [])
    if g.get("src") == ["tag:aws-edge"]
    and {"tag:k8s-public-gw", "tag:edge-gw"}.issubset(g.get("dst", []))
]
print("tagOwners_ok", not missing, "missing", missing)
print("service_channel_grants", svc)
if missing or not svc:
    raise SystemExit(1)
print("MERGE_OK")
PY

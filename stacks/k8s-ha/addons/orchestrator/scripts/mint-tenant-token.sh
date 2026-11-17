#!/usr/bin/env bash
# Mint a Hatchet API token for an existing tenant and optionally patch a consumer Secret.
# Usage:
#   ./mint-tenant-token.sh <tenant-slug> <token-name> [namespace] [secret-name]
# Examples:
#   ./mint-tenant-token.sh piggies-preprod piggies-preprod-isolated
#   ./mint-tenant-token.sh piggies-prod piggies-prod-isolated piggies-vetpharma piggies-hatchet
set -euo pipefail

SLUG="${1:?tenant slug required}"
TOKEN_NAME="${2:?token name required}"
NS="${3:-}"
SECRET="${4:-piggies-hatchet}"
KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/k8s-ha-admin.conf}"
export KUBECONFIG

# Resolve tenant id via admin API (in-pod env; no secret printed).
TENANT_ID="$(
  kubectl -n orchestrator exec deploy/hatchet-lite -- sh -c "
    set -e
    curl -sS -D /tmp/hdrs -X POST http://127.0.0.1:8888/api/v1/users/login \
      -H 'Host: orchestrator.lab.papita' -H 'content-type: application/json' \
      -d \"{\\\"email\\\":\\\"\$ADMIN_EMAIL\\\",\\\"password\\\":\\\"\$ADMIN_PASSWORD\\\"}\" -o /dev/null
    COOKIE=\$(grep -i '^set-cookie:' /tmp/hdrs | head -1 | sed 's/[Ss]et-[Cc]ookie: //;s/;.*//' )
    curl -sS -H 'Host: orchestrator.lab.papita' -H \"Cookie: \$COOKIE\" \
      http://127.0.0.1:8888/api/v1/users/memberships
  " | python3 -c "
import json,sys
slug=sys.argv[1]
data=json.load(sys.stdin)
for row in data.get('rows') or []:
    t=row.get('tenant') or {}
    meta=t.get('metadata') or {}
    if t.get('slug')==slug or (t.get('name')==slug):
        print(meta.get('id') or t.get('metadata',{}).get('id') or '')
        break
else:
    # fallback shapes
    for row in data.get('rows') or []:
        t=row.get('tenant') or row
        if t.get('slug')==slug:
            print((t.get('metadata') or {}).get('id','')); break
" "$SLUG"
)"

if [[ -z "${TENANT_ID}" ]]; then
  echo "error: could not resolve tenant id for slug=${SLUG}" >&2
  exit 1
fi
echo "tenant ${SLUG} -> ${TENANT_ID}"

tmpdir="$(mktemp -d)"
chmod 700 "$tmpdir"
trap 'rm -rf "$tmpdir"' EXIT

kubectl -n orchestrator exec deploy/hatchet-lite -- \
  /hatchet-admin token create --config /config --tenant-id "$TENANT_ID" --name "$TOKEN_NAME" \
  >"$tmpdir/out" 2>"$tmpdir/err"

TOKEN="$(
  python3 - <<PY
from pathlib import Path
raw=Path("$tmpdir/out").read_text()+Path("$tmpdir/err").read_text()
lines=[l.strip() for l in raw.splitlines() if l.strip()]
token=None
for l in lines:
    cand=l.split()[-1] if " " in l else l
    if cand.startswith("eyJ") or len(cand)>40:
        token=cand
if not token:
    raise SystemExit("no token in hatchet-admin output")
print(token)
PY
)"

if [[ -n "$NS" ]]; then
  kubectl -n "$NS" create secret generic "$SECRET" \
    --from-literal=HATCHET_CLIENT_TOKEN="$TOKEN" \
    --from-literal=HATCHET_CLIENT_HOST_PORT=hatchet-lite-grpc.orchestrator.svc.cluster.local:7070 \
    --from-literal=HATCHET_CLIENT_TLS_STRATEGY=none \
    --dry-run=client -o yaml | kubectl apply -f -
  echo "patched ${NS}/${SECRET}"
else
  echo "token minted (not printed). Pass namespace to patch a Secret."
fi

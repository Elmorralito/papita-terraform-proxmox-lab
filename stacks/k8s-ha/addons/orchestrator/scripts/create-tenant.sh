#!/usr/bin/env bash
# Create a Hatchet tenant via the control-plane admin API (in-pod ADMIN_* env).
# Usage:
#   ./create-tenant.sh <name> <slug> [environment]
# environment: development | production | … (Hatchet TenantEnvironment; optional)
set -euo pipefail

NAME="${1:?tenant name required}"
SLUG="${2:?tenant slug required}"
ENV_NAME="${3:-}"
KUBECONFIG="${KUBECONFIG:-${HOME}/.kube/k8s-ha-admin.conf}"
export KUBECONFIG

PAYLOAD="{\"name\":\"${NAME}\",\"slug\":\"${SLUG}\"}"
if [[ -n "$ENV_NAME" ]]; then
  PAYLOAD="{\"name\":\"${NAME}\",\"slug\":\"${SLUG}\",\"environment\":\"${ENV_NAME}\"}"
fi

kubectl -n orchestrator exec deploy/hatchet-lite -- sh -c "
set -e
curl -sS -D /tmp/hdrs -X POST http://127.0.0.1:8888/api/v1/users/login \
  -H 'Host: orchestrator.lab.papita' -H 'content-type: application/json' \
  -d \"{\\\"email\\\":\\\"\$ADMIN_EMAIL\\\",\\\"password\\\":\\\"\$ADMIN_PASSWORD\\\"}\" -o /dev/null
COOKIE=\$(grep -i '^set-cookie:' /tmp/hdrs | head -1 | sed 's/[Ss]et-[Cc]ookie: //;s/;.*//' )
code=\$(curl -sS -H 'Host: orchestrator.lab.papita' -H \"Cookie: \$COOKIE\" \
  -H 'content-type: application/json' -X POST http://127.0.0.1:8888/api/v1/tenants \
  -d '$PAYLOAD' -o /tmp/out -w '%{http_code}')
echo \"HTTP \$code\"
# Print id/name/slug only (strip long fields)
sed 's/\"[^\"]\{80,\}\"/\"…\"/g' /tmp/out
echo
"

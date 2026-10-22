#!/usr/bin/env bash
# Render piggies HTTPRoute with origin-verify from .secrets (never commit the value).
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/../../../../.." && pwd)"
SECRET_FILE="${ORIGIN_VERIFY_FILE:-$ROOT/.secrets/origin_verify_agroinversionesrbsas.txt}"
TEMPLATE="$ROOT/stacks/k8s-ha/addons/edge/routes/piggies-placeholder.yaml"
KUBECONFIG="${KUBECONFIG:-$HOME/.kube/k8s-ha-admin.conf}"

if [[ ! -f "$SECRET_FILE" ]]; then
  echo "missing origin secret: $SECRET_FILE" >&2
  exit 1
fi

ORIGIN_VERIFY="$(tr -d '\n' <"$SECRET_FILE")"
if [[ ${#ORIGIN_VERIFY} -lt 32 ]]; then
  echo "origin verify secret too short (<32)" >&2
  exit 1
fi

export KUBECONFIG
sed "s|REPLACE_ME_ORIGIN_VERIFY|${ORIGIN_VERIFY}|g" "$TEMPLATE" | kubectl apply -f -
echo "applied piggies-public HTTPRoute (origin-verify substituted)"

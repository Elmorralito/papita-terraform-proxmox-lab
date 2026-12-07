#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=stacks/k8s-ha/addons/external-secrets/versions.env
source "${SCRIPT_DIR}/versions.env"

for bin in kubectl helm; do
  command -v "$bin" >/dev/null 2>&1 || {
    echo "ERROR: ${bin} is required" >&2
    exit 1
  }
done

kubectl create namespace "${ESO_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n "${ESO_NAMESPACE}" get secret aws-ssm-creds >/dev/null 2>&1; then
  cat >&2 <<EOF
ERROR: Secret ${ESO_NAMESPACE}/aws-ssm-creds does not exist.
Create it out-of-band using the papita-eso IAM user access key before bootstrapping:

  kubectl -n ${ESO_NAMESPACE} create secret generic aws-ssm-creds \\
    --from-literal=access-key="<PAPITA_ESO_ACCESS_KEY_ID>" \\
    --from-literal=secret-access-key="<PAPITA_ESO_SECRET_ACCESS_KEY>"
EOF
  exit 1
fi

helm repo add external-secrets "${ESO_CHART_REPO}" --force-update >/dev/null
helm repo update external-secrets >/dev/null

helm upgrade --install "${ESO_RELEASE_NAME}" external-secrets/external-secrets \
  --namespace "${ESO_NAMESPACE}" \
  --version "${ESO_CHART_VERSION}" \
  --values "${SCRIPT_DIR}/values.yaml" \
  --wait \
  --timeout 5m

kubectl -n "${ESO_NAMESPACE}" rollout status deploy/external-secrets --timeout=180s
kubectl -n "${ESO_NAMESPACE}" rollout status deploy/external-secrets-webhook --timeout=180s
kubectl -n "${ESO_NAMESPACE}" rollout status deploy/external-secrets-cert-controller --timeout=180s

kubectl apply -f "${SCRIPT_DIR}/cluster-secret-store.yaml"
kubectl get clustersecretstore aws-ssm-lab

#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=stacks/k8s-ha/addons/argocd/versions.env
source "${SCRIPT_DIR}/versions.env"

for bin in kubectl helm openssl; do
  command -v "$bin" >/dev/null 2>&1 || {
    echo "ERROR: ${bin} is required" >&2
    exit 1
  }
done

kubectl create namespace "${ARGOCD_NAMESPACE}" --dry-run=client -o yaml | kubectl apply -f -

if ! kubectl -n "${ARGOCD_NAMESPACE}" get secret argocd-tls >/dev/null 2>&1; then
  tmp_dir="$(mktemp -d)"
  trap 'rm -rf "$tmp_dir"' EXIT
  openssl req -x509 -nodes -newkey rsa:2048 -days 825 \
    -keyout "${tmp_dir}/tls.key" -out "${tmp_dir}/tls.crt" \
    -subj "/CN=argocd.lab.papita/O=papita-lab" \
    -addext "subjectAltName=DNS:argocd.lab.papita" >/dev/null 2>&1
  kubectl -n "${ARGOCD_NAMESPACE}" create secret tls argocd-tls \
    --cert="${tmp_dir}/tls.crt" --key="${tmp_dir}/tls.key"
fi

helm repo add argo "${ARGOCD_CHART_REPO}" --force-update >/dev/null
helm repo update argo >/dev/null

helm upgrade --install "${ARGOCD_RELEASE_NAME}" argo/argo-cd \
  --namespace "${ARGOCD_NAMESPACE}" \
  --version "${ARGOCD_CHART_VERSION}" \
  --values "${SCRIPT_DIR}/values.yaml" \
  --wait \
  --timeout 10m

kubectl apply -f "${SCRIPT_DIR}/ingress.yaml"
kubectl apply -f "${SCRIPT_DIR}/projects/papita-apps.yaml"

echo "Argo CD ${ARGOCD_CHART_VERSION} bootstrapped in namespace ${ARGOCD_NAMESPACE}."
echo "Next: create GitHub App repo-creds Secret (see README.md), then apply apps/piggies-*.yaml when ready."

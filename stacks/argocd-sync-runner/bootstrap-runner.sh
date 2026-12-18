#!/usr/bin/env bash
set -euo pipefail

# Bootstrap the dedicated GitHub Actions runner (papita-argocd-sync) inside CT 233 (172.16.20.13).
# Usage (from workstation with gh authenticated):
#   RUNNER_TOKEN="$(gh api -X POST repos/Elmorralito/Piggies-VetPharma-Track/actions/runners/registration-token --jq .token)"
#   scp stacks/argocd-sync-runner/bootstrap-runner.sh root@172.16.20.13:/tmp/
#   ssh root@172.16.20.13 "RUNNER_TOKEN='${RUNNER_TOKEN}' bash /tmp/bootstrap-runner.sh"

RUNNER_VERSION="${RUNNER_VERSION:-2.339.0}"
REPO_URL="${REPO_URL:-https://github.com/Elmorralito/Piggies-VetPharma-Track}"
RUNNER_LABEL="${RUNNER_LABEL:-papita-argocd-sync}"
RUNNER_USER="${RUNNER_USER:-runner}"
RUNNER_DIR="/opt/actions-runner"

if [ -z "${RUNNER_TOKEN:-}" ]; then
  echo "RUNNER_TOKEN is required (mint via gh api -X POST repos/Elmorralito/Piggies-VetPharma-Track/actions/runners/registration-token --jq .token)" >&2
  exit 1
fi

apt-get update -qq
apt-get install -y -qq curl ca-certificates tar git >/dev/null

# Pin to lab Argo CD server version (piggies argo-prod-deploy sync job uses `argocd` on PATH).
# Prefer a host-side install when the CT cannot resolve github.com (common with LAN DNS/firewall).
ARGOCD_VERSION="${ARGOCD_VERSION:-v3.6.4}"
if [ ! -x /usr/local/bin/argocd ]; then
  if [ -x /tmp/argocd-linux-amd64 ]; then
    install -m 0755 /tmp/argocd-linux-amd64 /usr/local/bin/argocd
  else
    curl -fsSL --retry 3 --retry-delay 2 -o /tmp/argocd-linux-amd64 \
      "https://github.com/argoproj/argo-cd/releases/download/${ARGOCD_VERSION}/argocd-linux-amd64"
    install -m 0755 /tmp/argocd-linux-amd64 /usr/local/bin/argocd
    rm -f /tmp/argocd-linux-amd64
  fi
fi
/usr/local/bin/argocd version --client --short

if ! id -u "${RUNNER_USER}" >/dev/null 2>&1; then
  useradd --create-home --shell /bin/bash "${RUNNER_USER}"
fi

mkdir -p "${RUNNER_DIR}"
chown -R "${RUNNER_USER}:${RUNNER_USER}" "${RUNNER_DIR}"

su - "${RUNNER_USER}" -c "
  set -euo pipefail
  cd '${RUNNER_DIR}'
  if [ ! -f ./run.sh ]; then
    curl -sSL -o runner.tar.gz 'https://github.com/actions/runner/releases/download/v${RUNNER_VERSION}/actions-runner-linux-x64-${RUNNER_VERSION}.tar.gz'
    tar xzf runner.tar.gz
    rm -f runner.tar.gz
  fi
  ./config.sh --unattended --replace \
    --url '${REPO_URL}' \
    --token '${RUNNER_TOKEN}' \
    --labels '${RUNNER_LABEL}' \
    --name 'piggies-argocd-lxc'
"

cd "${RUNNER_DIR}"
./svc.sh install "${RUNNER_USER}" || true
./svc.sh start
echo "Runner ${RUNNER_LABEL} started on $(hostname -f)."

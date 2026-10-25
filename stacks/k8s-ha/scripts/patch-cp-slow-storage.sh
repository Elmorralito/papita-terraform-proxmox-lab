#!/usr/bin/env bash
# Patch a live stacked-etcd control plane for NFS-backed guest disks.
# Safe to re-run. Does not recreate certs (127.0.0.1 SAN needs kubeadm cert renew).
#
# Usage (from a host that can SSH as k8sadmin to all CPs):
#   ./stacks/k8s-ha/scripts/patch-cp-slow-storage.sh
#   CP_HOSTS="172.16.30.21 172.16.30.22 172.16.30.23" ./stacks/k8s-ha/scripts/patch-cp-slow-storage.sh
#
# Applies:
#   - etcd static pod: --heartbeat-interval=2000 --election-timeout=20000
#   - apiserver static pod: --etcd-healthcheck-timeout=15s
#   - workers (optional): /usr/lib/cni → /opt/cni/bin symlink
set -euo pipefail

CP_HOSTS="${CP_HOSTS:-172.16.30.21 172.16.30.22 172.16.30.23}"
WORKER_HOSTS="${WORKER_HOSTS:-172.16.30.31 172.16.30.32 172.16.30.33 172.16.30.34 172.16.30.35}"
SSH_USER="${SSH_USER:-k8sadmin}"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=12 -o StrictHostKeyChecking=accept-new)

ssh_ok() { "${SSH[@]}" "${SSH_USER}@$1" true 2>/dev/null; }

patch_etcd_manifest() {
  local host=$1
  "${SSH[@]}" "${SSH_USER}@${host}" 'sudo bash -s' <<'EOS'
set -euo pipefail
f=/etc/kubernetes/manifests/etcd.yaml
test -f "$f"
cp -a "$f" "/root/etcd.yaml.bak.$(date +%s)"
# upsert heartbeat / election
if grep -q -- '--heartbeat-interval=' "$f"; then
  sed -i -E 's/--heartbeat-interval=[0-9]+/--heartbeat-interval=2000/' "$f"
else
  sed -i '/- etcd$/a\    - --heartbeat-interval=2000' "$f"
fi
if grep -q -- '--election-timeout=' "$f"; then
  sed -i -E 's/--election-timeout=[0-9]+/--election-timeout=20000/' "$f"
else
  sed -i '/--heartbeat-interval=2000/a\    - --election-timeout=20000' "$f"
fi
grep -E 'heartbeat-interval|election-timeout' "$f"
EOS
}

patch_apiserver_manifest() {
  local host=$1
  "${SSH[@]}" "${SSH_USER}@${host}" 'sudo bash -s' <<'EOS'
set -euo pipefail
f=/etc/kubernetes/manifests/kube-apiserver.yaml
# Peer CPs may park apiserver during degraded recovery — skip quietly.
if [[ ! -f "$f" ]]; then
  echo "skip apiserver (manifest absent)"
  exit 0
fi
cp -a "$f" "/root/kube-apiserver.yaml.bak.$(date +%s)"
if grep -q -- '--etcd-healthcheck-timeout=' "$f"; then
  sed -i -E 's/--etcd-healthcheck-timeout=\S+/--etcd-healthcheck-timeout=15s/' "$f"
else
  sed -i '/- kube-apiserver$/a\    - --etcd-healthcheck-timeout=15s' "$f"
fi
# Never add --etcd-readiness-timeout (unknown on v1.32).
grep -E 'etcd-healthcheck-timeout' "$f"
EOS
}

ensure_cni_symlink() {
  local host=$1
  "${SSH[@]}" "${SSH_USER}@${host}" 'sudo bash -s' <<'EOS'
set -euo pipefail
if [[ -L /usr/lib/cni ]]; then
  echo "cni symlink ok -> $(readlink /usr/lib/cni)"
elif [[ -d /opt/cni/bin ]]; then
  mkdir -p /usr/lib
  ln -sfn /opt/cni/bin /usr/lib/cni
  echo "cni linked /usr/lib/cni -> /opt/cni/bin"
else
  echo "warn: /opt/cni/bin missing on $(hostname)"
fi
EOS
}

echo "== control planes =="
for h in $CP_HOSTS; do
  if ! ssh_ok "$h"; then
    echo "SKIP $h (ssh failed)"
    continue
  fi
  echo "-- $h"
  patch_etcd_manifest "$h"
  patch_apiserver_manifest "$h"
  ensure_cni_symlink "$h"
done

echo "== workers (CNI path) =="
for h in $WORKER_HOSTS; do
  if ! ssh_ok "$h"; then
    echo "SKIP $h (ssh failed)"
    continue
  fi
  echo "-- $h"
  ensure_cni_symlink "$h"
done

echo
echo "Done. Re-apply kube-vip addon (hostIP API endpoint):"
echo "  kubectl apply -f stacks/k8s-ha/addons/kube-vip/kube-vip-ds.yaml"
echo "Static pod edits restart components via kubelet — watch etcd quorum before restoring parked peers."

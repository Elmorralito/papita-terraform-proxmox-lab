#!/usr/bin/env bash
# Bring live K8s workers in line with the worker cloud-init kubelet reserves:
#   - /etc/kubernetes/kubelet.conf.d/10-papita-reserves.conf (kubeReserved / systemReserved / evictionHard)
#   - /etc/systemd/system/kubelet.service.d/20-papita-config-dir.conf (--config-dir, on by default since v1.30)
# Keep both heredocs identical to modules/k8s-worker-pool/templates/cloud-init.yaml.tftpl.
# Safe to re-run; patches one worker at a time and stops if kubelet does not come back with --config-dir.
#
# Usage (from a host that can SSH as k8sadmin to all workers):
#   ./stacks/k8s-ha/scripts/patch-worker-kubelet-reserves.sh
#   WORKER_HOSTS="172.16.30.31 172.16.30.32" ./stacks/k8s-ha/scripts/patch-worker-kubelet-reserves.sh
set -euo pipefail

WORKER_HOSTS="${WORKER_HOSTS:-172.16.30.31 172.16.30.32}"
SSH_USER="${SSH_USER:-k8sadmin}"
SSH=(ssh -o BatchMode=yes -o ConnectTimeout=12 -o StrictHostKeyChecking=accept-new)

ssh_ok() { "${SSH[@]}" "${SSH_USER}@$1" true 2>/dev/null; }

patch_worker() {
  local host=$1
  "${SSH[@]}" "${SSH_USER}@${host}" 'sudo bash -s' <<'EOS'
set -euo pipefail

# EnvironmentFile= beats Environment=, so a KUBELET_EXTRA_ARGS line here would mask the drop-in.
if [[ -f /etc/default/kubelet ]] && grep -Eq '^[[:space:]]*KUBELET_EXTRA_ARGS=' /etc/default/kubelet; then
  echo "ERROR: /etc/default/kubelet sets KUBELET_EXTRA_ARGS, which overrides the systemd drop-in." >&2
  echo "       Move its flags into 20-papita-config-dir.conf (or remove the line), then re-run." >&2
  exit 1
fi

install -d -m 0755 /etc/kubernetes/kubelet.conf.d /etc/systemd/system/kubelet.service.d

cat > /etc/kubernetes/kubelet.conf.d/10-papita-reserves.conf <<'EOF'
apiVersion: kubelet.config.k8s.io/v1beta1
kind: KubeletConfiguration
kubeReserved:
  cpu: "250m"
  memory: "512Mi"
  ephemeral-storage: "1Gi"
systemReserved:
  cpu: "250m"
  memory: "512Mi"
  ephemeral-storage: "1Gi"
# Setting any evictionHard signal zeroes the unset ones, so restate the kubelet disk/inode defaults.
evictionHard:
  memory.available: "500Mi"
  nodefs.available: "10%"
  nodefs.inodesFree: "5%"
  imagefs.available: "15%"
  imagefs.inodesFree: "5%"
EOF
chmod 0644 /etc/kubernetes/kubelet.conf.d/10-papita-reserves.conf

cat > /etc/systemd/system/kubelet.service.d/20-papita-config-dir.conf <<'EOF'
[Service]
Environment="KUBELET_EXTRA_ARGS=--config-dir=/etc/kubernetes/kubelet.conf.d"
EOF
chmod 0644 /etc/systemd/system/kubelet.service.d/20-papita-config-dir.conf

systemctl daemon-reload
systemctl restart kubelet

for _ in $(seq 1 15); do
  systemctl is-active --quiet kubelet && break
  sleep 2
done
systemctl is-active --quiet kubelet

pid=$(systemctl show -p MainPID --value kubelet)
if ! tr '\0' ' ' <"/proc/${pid}/cmdline" | grep -q -- '--config-dir=/etc/kubernetes/kubelet.conf.d'; then
  echo "ERROR: kubelet on $(hostname) is running without --config-dir; reserves are not in effect." >&2
  exit 1
fi
echo "kubelet active on $(hostname) with --config-dir"
EOS
}

echo "== patching worker kubelet reserves =="
for h in $WORKER_HOSTS; do
  if ! ssh_ok "$h"; then
    echo "SKIP $h (ssh failed)"
    continue
  fi
  echo "-- $h"
  patch_worker "$h"
done

echo
echo "Done. Verify Allocatable dropped by the reserves on each worker:"
echo "  kubectl get nodes -o custom-columns=NAME:.metadata.name,CAP_MEM:.status.capacity.memory,ALLOC_MEM:.status.allocatable.memory,CAP_CPU:.status.capacity.cpu,ALLOC_CPU:.status.allocatable.cpu"

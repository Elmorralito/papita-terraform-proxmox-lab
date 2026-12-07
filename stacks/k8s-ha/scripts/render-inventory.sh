#!/usr/bin/env bash
# Render Ansible inventory YAML from the k8s-ha stack.
#
# Usage (repo root):
#   ./stacks/k8s-ha/scripts/render-inventory.sh [output-path]
#
# Default: stacks/k8s-ha/inventory/generated/hosts.yml (gitignored).
# Prefers `terraform output -json ansible_inventory` when state exists;
# otherwise builds the same shape from spoke_contract.fixture.json.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
INFRA="${ROOT}/stacks/k8s-ha/infra"
OUT="${1:-${ROOT}/stacks/k8s-ha/inventory/generated/hosts.yml}"

mkdir -p "$(dirname "$OUT")"

command -v terraform >/dev/null || { echo "terraform not on PATH" >&2; exit 1; }
command -v python3 >/dev/null || { echo "python3 not on PATH" >&2; exit 1; }

cd "$INFRA"
if [[ ! -d .terraform ]]; then
  terraform init -backend=false -input=false >/dev/null
fi

dump_py='
import json, sys

def dump(obj, indent=0):
    sp = "  " * indent
    if isinstance(obj, dict):
        if not obj:
            return "{}\n"
        lines = []
        for k, v in obj.items():
            key = str(k)
            if isinstance(v, (dict, list)):
                lines.append(f"{sp}{key}:")
                lines.append(dump(v, indent + 1).rstrip("\n"))
            else:
                if isinstance(v, bool):
                    val = "true" if v else "false"
                elif v is None:
                    val = "null"
                elif isinstance(v, (int, float)):
                    val = str(v)
                else:
                    s = str(v)
                    val = json.dumps(s) if (any(c in s for c in ":#{}[]&*!|>%@`'\''\"") or s == "") else s
                lines.append(f"{sp}{key}: {val}")
        return "\n".join(lines) + "\n"
    if isinstance(obj, list):
        if not obj:
            return "[]\n"
        lines = []
        for item in obj:
            if isinstance(item, (dict, list)):
                lines.append(f"{sp}-")
                lines.append(dump(item, indent + 1).rstrip("\n"))
            else:
                lines.append(f"{sp}- {item}")
        return "\n".join(lines) + "\n"
    return f"{sp}{json.dumps(obj)}\n"

raw = json.load(sys.stdin)
if isinstance(raw, dict) and "value" in raw and "type" in raw:
    raw = raw["value"]
sys.stdout.write(dump(raw))
'

if terraform output -json ansible_inventory >/tmp/k8s-ha-inv.json 2>/dev/null; then
  python3 -c "$dump_py" </tmp/k8s-ha-inv.json >"$OUT"
  rm -f /tmp/k8s-ha-inv.json
else
  python3 -c "
import json
from pathlib import Path
lab = json.loads(Path('spoke_contract.fixture.json').read_text())
k8s = lab['k8s']
ring = sorted(lab['nodes'])
entry_node = lab.get('entry_node') or ('pve-001' if 'pve-001' in ring else (ring[0] if ring else ''))
worker_ring = [n for n in ring if n != entry_node] or ring
cps = k8s['control_planes']
cp_nodes = {
    n: (cp.get('pve_node') or (entry_node if len(cps) == 1 else ring[idx % len(ring)]))
    for idx, (n, cp) in enumerate(sorted(cps.items()))
}
w_nodes = {
    n: (w.get('pve_node') or worker_ring[idx % len(worker_ring)])
    for idx, (n, w) in enumerate(sorted(k8s['workers'].items()))
}
lb_nodes = {
    n: (lb.get('pve_node') or ring[idx % len(ring)])
    for idx, (n, lb) in enumerate(sorted(k8s['load_balancers'].items()))
}
inv = {
  'all': {
    'vars': {
      'ansible_user': 'k8sadmin',
      'ansible_python_interpreter': '/usr/bin/python3',
      'cluster_name': lab['cluster_name'],
      'kubernetes_api_vip': k8s['api_vip'],
      'kubernetes_api_dns': k8s['api_dns_name'],
      'kubernetes_api_port': k8s['api_port'],
      'kubernetes_api_endpoint': f\"{k8s['api_vip']}:6443\",
      'kubernetes_control_plane_endpoint': f\"{k8s['api_dns_name']}:{k8s['api_port']}\",
      'kubernetes_ingress_vip': k8s.get('ingress_vip'),
      'proxmox_template_vm_id': k8s.get('template_vm_id'),
      'proxmox_snippet_datastore': k8s.get('snippet_datastore'),
      'proxmox_vm_datastore': k8s.get('vm_datastore'),
      'kubeadm_config_path': '/etc/kubernetes/kubeadm-cluster.yaml',
    },
    'children': {
      'k8s_api_lb': {'hosts': {n: {'ansible_host': lb['ip'], 'vmid': lb['vm_id'], 'pve_node': lb_nodes[n]} for n, lb in k8s['load_balancers'].items()}},
      'k8s_control_plane': {'hosts': {n: {'ansible_host': cp['ip'], 'vmid': cp['vm_id'], 'pve_node': cp_nodes[n], 'bootstrap_primary': n == 'k8s-cp-01'} for n, cp in cps.items()}},
      'k8s_workers': {'hosts': {n: {'ansible_host': w['ip'], 'vmid': w['vm_id'], 'pve_node': w_nodes[n]} for n, w in k8s['workers'].items()}},
    },
  }
}
print(json.dumps({'value': inv, 'type': ['object'], 'sensitive': False}))
" | python3 -c "$dump_py" >"$OUT"
fi

echo "Wrote $OUT"

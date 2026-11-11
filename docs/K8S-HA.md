# Kubernetes HA on Proxmox (`pvecm-oldtimers`)

Hub IaC for a multi-node Kubernetes cluster on the existing Proxmox VE 9 cluster. Terraform owns VMs, placement, shared disks, cloud-init prep, and PVE HA resources. **kubeadm init/join, CNI, CSI, and ingress stay out of band.**

## Ops status (verified 2026-09-23)

| Item                     | Status                                                                                                    |
| ------------------------ | --------------------------------------------------------------------------------------------------------- |
| Snippets on shared store | **Done** — `truenas-nfs-media` content includes `snippets`                                                |
| Cloud-init template      | **Done** — VMID **9000** `debian-13-genericcloud` (rebuild script under `stacks/k8s-ha/scripts/`)         |
| Target topology          | **[K8S-ARCHITECTURE.md](./K8S-ARCHITECTURE.md)** — kube-vip API VIP; 3× thin CP; 5× medium workers (full) |
| API LB VMs 240/241       | **Retired** — replaced by kube-vip addon                                                                  |
| MetalLB + ingress        | Ingress VIP `.50` unchanged                                                                               |
| Scale in/out             | `stacks/k8s-ha/scripts/scale-capacity.sh` (`sizing_profile` full \| energy-save)                          |

## Monitoring (external LXC)

Prometheus + Alertmanager run on Debian LXC **CT 231** (`172.16.20.11`) —
stack `k8s-monitor` — not in-cluster `kube-prometheus-stack`. Grafana is on the
QDevice Pi: `http://172.16.0.99:3000`. Scrapes API VIP `172.16.30.10:6443` after
addon bootstrap (`stacks/k8s-monitor/addons/` / `papita-proxmox-lab` monitoring tree).

Deploy via PR comment **`atlantis apply`** ([docs/ATLANTIS.md](./ATLANTIS.md)); `k8s-ha` is a live Atlantis spoke. Migrate local state to S3 before the first CI apply if guests already exist (`stacks/k8s-ha/README.md`). kubeadm remains out of band.

## Topology (planned)

| Role           | Count | VMIDs    | LAN IPs        | Placement (full)                              |
| -------------- | ----- | -------- | -------------- | --------------------------------------------- |
| API VIP        | 1     | —        | `172.16.30.10` | kube-vip on control planes                    |
| Control plane  | 3     | 242–244  | `.21`–`.23`    | round-robin `pve-001` / `pve-003` / `pve-004` |
| Workers        | 5     | 245–249  | `.31`–`.35`    | round-robin 001, 003, 004, 001, 003           |
| Clone template | 1     | **9000** | —              | `pve-001`                                     |
| Snippets       | —     | —        | —              | `truenas-nfs-media`                           |

Energy-save drops workers 03–05 and shrinks CP/worker sizes — see architecture doc.

PVE 9 `harule` node-affinity is **per guest**: the round-robin `pve_node` gets the highest priority; remaining `ha_nodes` (sorted cluster members) are failover only. A shared ranking that puts `pve-001` first for every resource will pack the whole cluster onto the entry node.

## Modules / stack

- `modules/k8s-api-lb` — HAProxy + Keepalived; PVE 9 `haresource` + `harule`
- `modules/k8s-control-plane` — three CP VMs; kubeadm config on disk only
- `modules/k8s-worker-pool` — IaC-scaled workers (not Cluster Autoscaler)
- `stacks/k8s-ha` — composes the three; fixture CI with `manage=false`

Facts live in `modules/cluster-facts` → `spoke_contract.k8s`.

## Bootstrap (after live apply)

Full runbook: **[K8S-BOOTSTRAP.md](./K8S-BOOTSTRAP.md)** (VIP check → `kubeadm init` on `k8s-cp-01` → join → CNI → workers).

Inventory for Ansible / scripts:

```bash
./stacks/k8s-ha/scripts/render-inventory.sh
# writes stacks/k8s-ha/inventory/generated/hosts.yml
```

Stack outputs: `ansible_inventory`, `inventory_hosts`, `bootstrap`.

## Auto-scaling

| Layer                   | Approach                                                                     |
| ----------------------- | ---------------------------------------------------------------------------- |
| Control plane / API VIP | Fixed size                                                                   |
| Workers                 | Add keys to `k8s.workers` or pass `workers_override`; Terraform apply + join |
| Pods                    | HPA after metrics-server                                                     |
| Cluster Autoscaler      | Deferred — not required for lab v1                                           |

## Provider pin

New K8s modules use `bpg/proxmox` `~> 0.113.1` (same as `misc-core` / `lxc-guest`). Do not reintroduce legacy `proxmox_hagroup` on PVE 9.

## Ops notes (papita-proxmox-lab)

- Overlay: `deploy/setup/misc/cluster/default.truenas.nfs.env` media content includes `snippets`.
- Template `chattr +i` warning on NFS during `qm template` is expected and non-fatal.
- TrueNAS Cursor MCP hostname `truenas-scale-oldtimers…` did not resolve on the workstation; use LAN `172.16.0.100` or fix MagicDNS. PVE SSH entry: `root@pve-endpoint-node-oldtimers.tailnet.example.ts.net`.

# Kubernetes HA on Proxmox (`pvecm-oldtimers`)

Hub IaC for a multi-node Kubernetes cluster on the existing Proxmox VE 9 cluster. Terraform owns VMs, placement, shared disks, cloud-init prep, and PVE HA resources. **kubeadm init/join, CNI, CSI, and ingress stay out of band.**

## Ops status (verified 2026-09-23)

| Item                     | Status                                                                                                      |
| ------------------------ | ----------------------------------------------------------------------------------------------------------- |
| Snippets on shared store | **Done** — `truenas-nfs-media` content includes `snippets`                                                  |
| Cloud-init template      | **Done** — VMID **9000** `ubuntu-2404-cloud` on `truenas-nfs-main`                                          |
| NFS on `pve-003`         | **Done** — write test on `truenas-nfs-main` succeeded                                                       |
| kubeadm HA cluster       | **Done** — 3 CP + 2 workers Ready; API VIP `172.16.30.10:6443`                                              |
| MetalLB + ingress        | **Done** — pool `.50–.59`; ingress VIP `.50`; **2 replicas** + PDB                                          |
| metrics-server           | **Done** — `kubectl top nodes` works                                                                        |
| NFS CSI                  | **Done** — SC `nfs-csi` → TrueNAS `/mnt/main_data_storage/k8s-csi`                                          |
| Lab DNS                  | **Mitigated** — CoreDNS hosts for `api`/`ingress`; guest `/etc/hosts`; pfSense override still recommended   |
| Placement                | **pve-001:** lb-01+worker-02 · **pve-002:** cp-01 · **pve-003:** cp-02+worker-01 · **pve-004:** lb-02+cp-03 |

## Monitoring (external LXC)

Prometheus + Alertmanager run on Debian LXC **CT 231** (`172.16.20.11`) —
stack `k8s-monitor` — not in-cluster `kube-prometheus-stack`. Grafana is on the
QDevice Pi: `http://172.16.0.99:3000`. Scrapes API VIP `172.16.30.10:6443` after
addon bootstrap (`stacks/k8s-monitor/addons/` / `papita-proxmox-lab` monitoring tree).

Deploy via PR comment **`atlantis apply`** ([docs/ATLANTIS.md](./ATLANTIS.md)); `k8s-ha` is a live Atlantis spoke. Migrate local state to MinIO before the first CI apply if guests already exist (`stacks/k8s-ha/README.md`). kubeadm remains out of band.

## Topology (planned)

| Role           | Count | VMIDs    | LAN IPs        | Placement                         |
| -------------- | ----- | -------- | -------------- | --------------------------------- |
| API VIP        | 1     | —        | `172.16.30.10` | Keepalived floating IP            |
| API LB         | 2     | 240–241  | `.11`/`.12`    | `pve-001` / `pve-004`             |
| Control plane  | 3     | 242–244  | `.21`–`.23`    | `pve-002` / `pve-003` / `pve-004` |
| Workers        | 2     | 245–246  | `.31`/`.32`    | `pve-003` / `pve-001`             |
| Clone template | 1     | **9000** | —              | `pve-001` (source only)           |
| Snippets       | —     | —        | —              | `truenas-nfs-media`               |

K8s guests per node: **pve-001×1**, **pve-002×2**, **pve-003×2**, **pve-004×2** (keeps stacked-etcd off the busy entry node).

PVE 9 `harule` node-affinity is **per guest**: the declared `pve_node` gets the highest priority; remaining `ha_nodes` are failover only. A shared ranking that puts `pve-001` first for every resource will pack the whole cluster onto the entry node.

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

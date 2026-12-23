# Kubernetes HA on Proxmox (`pvecm-oldtimers`)

Hub IaC for a multi-node Kubernetes cluster on the existing Proxmox VE 9 cluster. Terraform owns VMs, placement, shared disks, cloud-init prep, and PVE HA resources. **kubeadm init/join, CNI, CSI, and ingress stay out of band.**

## Ops status (target vs. live migration)

> **Live migration in progress (`2026-12-06`):** The tables below describe the **target** `1×CP + 2×20G` redesign merged in PR [#121](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/121), whose `atlantis-apply` has not executed yet on `k8s-ha`. For exact live cluster, VM, and Phase 0–3 status, see **[docs/MIGRATION-STATE.md](./MIGRATION-STATE.md)** and [#127](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/127).

| Item                     | Status                                                                                                                                 |
| ------------------------ | -------------------------------------------------------------------------------------------------------------------------------------- |
| Snippets on shared store | **Done** — `truenas-nfs-media` content includes `snippets`                                                                             |
| Cloud-init template      | **Done** — VMID **9000** `debian-13-genericcloud` (rebuild script under `stacks/k8s-ha/scripts/`)                                      |
| Target topology          | **[K8S-ARCHITECTURE.md](./K8S-ARCHITECTURE.md)** — kube-vip API VIP; 1× CP (`pve-001` `local-lvm`); 2× 20 GiB workers (`full` default) |
| API LB VMs 240/241       | **Retired** — replaced by kube-vip addon                                                                                               |
| MetalLB + ingress        | Ingress VIP `.50` / Envoy `.51`                                                                                                        |
| Scale in/out             | `stacks/k8s-ha/scripts/scale-capacity.sh` (`sizing_profile` full \| energy-save)                                                       |

## Monitoring (external LXC)

Prometheus + Alertmanager run on Debian LXC **CT 231** (`172.16.20.11`) —
stack `k8s-monitor` — not in-cluster `kube-prometheus-stack`. Grafana is on the
QDevice Pi: `http://172.16.0.99:3000`. Scrapes API VIP `172.16.30.10:6443` after
addon bootstrap (`stacks/k8s-monitor/addons/` / `papita-proxmox-lab` monitoring tree).

Deploy via PR comment **`terraformer apply`** (alias **`atlantis apply`**) ([docs/ATLANTIS.md](./ATLANTIS.md)); `k8s-ha` is a live Atlantis spoke. Migrate local state to S3 before the first CI apply if guests already exist (`stacks/k8s-ha/README.md`). kubeadm remains out of band.

## Topology

| Role           | Count | VMIDs    | LAN IPs        | Placement (`full` default)                |
| -------------- | ----- | -------- | -------------- | ----------------------------------------- |
| API VIP        | 1     | —        | `172.16.30.10` | kube-vip on `k8s-cp-01`                   |
| Control plane  | 1     | 242      | `.21`          | `pve-001` (`local-lvm`, `max_relocate=0`) |
| Workers        | 2     | 245–246  | `.31`–`.32`    | keeper-free ring: `pve-003`, `pve-004`    |
| Clone template | 1     | **9000** | —              | `pve-001`                                 |
| Snippets       | —     | —        | —              | `truenas-nfs-media`                       |

`energy-save` drops `worker-02` (`246`) so `pve-004` can power off — see [K8S-ARCHITECTURE.md](./K8S-ARCHITECTURE.md).

PVE 9 `harule` node-affinity is **per guest**: each guest's `pve_node` gets the highest priority; remaining `ha_nodes` (sorted cluster members) are failover only. `k8s-cp-01` keeps `max_relocate=0` because its disk stays on `local-lvm`.

## Modules / stack

- `modules/k8s-api-lb` — legacy HAProxy + Keepalived (empty map under `kube-vip`)
- `modules/k8s-control-plane` — single or 3-node control-plane VMs (`local-lvm` or shared store); kubeadm config on disk only
- `modules/k8s-worker-pool` — IaC-scaled PVE-HA workers on `truenas-nfs-main` (not Cluster Autoscaler)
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

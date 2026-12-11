# Kubernetes architecture (PVE lab capacity)

Hardware-aware topology for the three-node Proxmox cluster (`pve-001`, `pve-003`, `pve-004`). Control-plane disks live on `pve-001` `local-lvm` for fast etcd `fdatasync`; worker disks live on `truenas-nfs-main` under PVE HA. **RAM and vCPU are the limiters.**

## Hardware budget (verified 2026-12-04)

| Pool                                        |    vCPU |           RAM |
| ------------------------------------------- | ------: | ------------: |
| Raw cluster (`pve-001/003/004`)             |      36 |     93.16 GiB |
| After ~4 GiB / 2 vCPU host reserve/node     |      30 |    ~81.16 GiB |
| Non-k8s keepers (`CT 230/231/232` on `001`) |       8 |     14.00 GiB |
| **Available for k8s (`full` 3-node)**       | **~22** | **67.16 GiB** |

**Node placement constraint:** `pve-001` (`12c / 31.04 GiB`) hosts all `14.00 GiB / 8 vCPU` of LXC keepers (`CT 230` Postgres, `CT 231` Prometheus/Alertmanager, `CT 232` `papita-lab-runner`), leaving `13.04 GiB` strict RAM after host reserve. Placing `k8s-cp-01` (`4c / 4 GiB` on `local-lvm`) on `pve-001` keeps `9.04 GiB` spare RAM on `pve-001` and frees `pve-003` (`16c / 31.09 GiB`) and `pve-004` (`8c / 31.03 GiB`) exclusively for PVE-HA workers.

## Target topology

| Role          |                 Count | `full` (3 PVE default)           | `energy-save` (fallback) | Notes                                                                                                                 |
| ------------- | --------------------: | -------------------------------- | ------------------------ | --------------------------------------------------------------------------------------------------------------------- |
| API VIP       |                     1 | `172.16.30.10`                   | same                     | **kube-vip** ARP on `k8s-cp-01` — **no dedicated LB VMs**                                                             |
| Control plane |                     1 | **4c / 4 GiB**                   | **4c / 4 GiB**           | `pve-001` `local-lvm` (`max_relocate=0`); etcd backups on NFS logs                                                    |
| Workers       | 2 `full` / 1 `energy` | **8c / 20 GiB**, **6c / 20 GiB** | **8c / 20 GiB**          | `truenas-nfs-main`, PVE HA `max_relocate=0` (3 nodes; `3` once 4th PVE joins); keeper-free nodes (`pve-001` excluded) |
| Ingress VIPs  |                     2 | `.50` / `.51`                    | same                     | MetalLB (`.50` nginx, `.51` Envoy)                                                                                    |

**`full` pack (default):** `4c/4G` CP + `8c/20G` (`worker-01`) + `6c/20G` (`worker-02`) = **`18 vCPU / 44.00 GiB`** (`0%` CPU/RAM overcommit, **`23.16 GiB` cluster buffer**, **`40.00 GiB` worker pool**).

**4th PVE node ready:** `worker_nodes` omits `pve-001` (`entry_node`). When a 4th hypervisor joins `cluster-facts`, adding `k8s-worker-03` (`247`, `.33`, `6c / 20 GiB`) slots cleanly onto node #4 (`60.00 GiB` workers) with zero changes to `pve-001`, `pve-003`, or `pve-004`.

**`energy-save` fallback (`pve-004` offline):** `4c/4G` CP + `8c/20G` `worker-01` = **`12 vCPU / 24.00 GiB`** (fits `pve-001 + pve-003` with `+16.13 GiB` buffer; single-worker disables pod anti-affinity while `pve-004` is off).

### Placement

| Guest         | VMID | IP    | Node        | Storage            | HA (`max_relocate`) |
| ------------- | ---: | ----- | ----------- | ------------------ | ------------------- |
| k8s-cp-01     |  242 | `.21` | **pve-001** | `local-lvm`        | `0` (pinned)        |
| k8s-worker-01 |  245 | `.31` | **pve-003** | `truenas-nfs-main` | `0` (`3` on 4+ PVE) |
| k8s-worker-02 |  246 | `.32` | **pve-004** | `truenas-nfs-main` | `0` (`3` on 4+ PVE) |

Retired VMs: **240/241** (HAProxy/Keepalived LBs), **243/244** (`k8s-cp-02`/`03`), **247/248/249** (`worker-03`–`05` until 4th PVE node joins for `247`).

## Trade-offs & resilience

- **Single control plane:** Losing `pve-001` or `k8s-cp-01` pauses `172.16.30.10:6443` (kubectl, scheduling, GitOps syncs) until `pve-001` recovers; running worker Pods continue serving traffic. Schedule `etcdctl snapshot save` cron to `/mnt/pve/truenas-nfs-logs`.
- **Two `20 GiB` workers on 3 nodes:** `20 + 20 = 40 GiB` cannot co-reside on one `31 GiB` node today, and relocating a `20 GiB` worker onto `pve-001` (`9.04 GiB` spare) would overcommit the host. Workers therefore use `worker_max_relocate = 0` and exclude `pve-001` from `ha_nodes`; single-worker-node failure is absorbed by Kubernetes pod rescheduling onto the surviving `20 GiB` worker (`~18.0 GiB` K8s Allocatable after kubelet reserves vs `~4.7 GiB` cluster requests). Set `worker_max_relocate = 3` once the 4th PVE node joins.
- **Kubelet resource reserves:** Worker cloud-init (and `stacks/k8s-ha/scripts/patch-worker-kubelet-reserves.sh` for live workers) installs `/etc/kubernetes/kubelet.conf.d/10-papita-reserves.conf` (`kubeReserved` and `systemReserved` `250m/512Mi/1Gi`; `evictionHard` `memory.available<500Mi` plus the default `nodefs`/`imagefs` space and inode thresholds, which kubelet zeroes when only some signals are set) and points kubelet at it with the systemd drop-in `kubelet.service.d/20-papita-config-dir.conf` (`--config-dir`). Pod memory pressure evicts Pods before it starves `kubelet`/`containerd`.

## Scale automation

```bash
./stacks/k8s-ha/scripts/scale-capacity.sh out --apply                    # WoL → sizing_profile=full (+ worker-02)
./stacks/k8s-ha/scripts/scale-capacity.sh in --apply --power-off-peers   # drain/remove worker-02 → energy-save → stop pve-004
```

See also: [K8S-HA.md](./K8S-HA.md), [K8S-BOOTSTRAP.md](./K8S-BOOTSTRAP.md), [ORCHESTRATOR.md](./ORCHESTRATOR.md), `stacks/k8s-ha/addons/kube-vip/`.

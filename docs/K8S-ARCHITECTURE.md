# Kubernetes architecture (PVE lab capacity)

Hardware-aware redesign for the four-node Proxmox cluster. Guest disks stay on TrueNAS NFS; **RAM and vCPU are the limiters**.

## Hardware budget

| Pool                           |    vCPU |         RAM |
| ------------------------------ | ------: | ----------: |
| Raw cluster                    |      44 |    ~124 GiB |
| After ~4 GiB host reserve/node |     ~36 |    ~108 GiB |
| Non-k8s keepers (LXC + misc)   |     ~10 |     ~18 GiB |
| **Available for k8s**          | **~36** | **~90 GiB** |

**Keep-pair (energy-save):** normally **pve-001 + pve-003** (12+16 threads). After host reserve + LXC on 001 ≈ **~36 GiB / ~24 vCPU** for _all_ k8s guests that must stay up. Fat 24 GiB CPs cannot coexist with that mode.

## Target topology

| Role          |             Count | Full (4 PVE up) | Energy-save (2 PVE) | Notes                                                        |
| ------------- | ----------------: | --------------- | ------------------- | ------------------------------------------------------------ |
| API VIP       |                 1 | `172.16.30.10`  | same                | **kube-vip** ARP on control planes — **no dedicated LB VMs** |
| Control plane |                 3 | **4c / 8 GiB**  | **2c / 4 GiB**      | Stacked etcd; thin so workers get the budget                 |
| Workers       | 5 full / 2 energy | **6c / 12 GiB** | **4c / 8 GiB**      | Workload plane; resize via `sizing_profile`                  |
| Ingress VIP   |                 1 | `172.16.30.50`  | same                | MetalLB (unchanged)                                          |

**Full pack:** 3×8 GiB CP + 5×12 GiB workers = **84 GiB / 42 vCPU** (mild CPU overcommit; RAM within ~90 GiB).

**Energy-save pack:** 3×4 GiB CP + 2×8 GiB workers = **28 GiB** — fits keep-pair with headroom.

### Placement (round-robin)

Guest names are sorted and walked across `sort(keys(nodes))`. With `pve-001`, `pve-003`, `pve-004` the ring is:

| Guest         | VMID | IP    | Node        | Ring index |
| ------------- | ---: | ----- | ----------- | ---------: |
| k8s-cp-01     |  242 | `.21` | **pve-001** |          0 |
| k8s-cp-02     |  243 | `.22` | **pve-003** |          1 |
| k8s-cp-03     |  244 | `.23` | **pve-004** |          2 |
| k8s-worker-01 |  245 | `.31` | **pve-001** |          0 |
| k8s-worker-02 |  246 | `.32` | **pve-003** |          1 |
| k8s-worker-03 |  247 | `.33` | **pve-004** |          2 |
| k8s-worker-04 |  248 | `.34` | **pve-001** |          3 |
| k8s-worker-05 |  249 | `.35` | **pve-003** |          4 |

Adding or removing a cluster member changes later indexes, so existing guests can move. Control planes and workers each have their own ring.

Retired: **VM 240/241** (HAProxy/Keepalived API LBs).

## Scale automation

```bash
./stacks/k8s-ha/scripts/scale-capacity.sh out --apply   # WoL → sizing_profile=full (+ workers 03–05)
./stacks/k8s-ha/scripts/scale-capacity.sh in --apply --power-off-peers  # shrink → energy-save → stop peers
```

`workers_override` / profile map drops workers 03–05 on energy-save (Terraform destroy those VMs on scale-in). Join new workers with kubeadm after scale-out create.

## Redeploy outline

1. Scale-out to 4 nodes online; backup etcd / critical PVCs.
2. Apply new fixture (`load_balancers = {}`, thin CP, 5 workers) with `manage=true` — destroys 240/241, resizes/recreates as planned.
3. Bootstrap: kubeadm with existing `controlPlaneEndpoint` DNS → VIP; install **kube-vip** addon before relying on VIP without HAProxy.
4. Join workers 03–05; MetalLB/ingress unchanged.
5. Day-to-day: `scale-capacity.sh in|out`.

See also: [K8S-HA.md](./K8S-HA.md), [K8S-BOOTSTRAP.md](./K8S-BOOTSTRAP.md), [ORCHESTRATOR.md](./ORCHESTRATOR.md) (shared Hatchet Lite on `energy-save`), `stacks/k8s-ha/addons/kube-vip/`.

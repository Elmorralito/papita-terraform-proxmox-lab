# Argo CD GitOps & `k8s-ha` Topology Migration State

**Snapshot:** `2026-12-06 ~22:32 UTC` (`17:32 ET`)
**Tracking epic:** [#127](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/127)
**Design & target plan:** [docs/research/argocd-gitops-and-topology-redesign.md](./research/argocd-gitops-and-topology-redesign.md)
**Companion state docs:**
- PVE Ops & MCP (`papita-proxmox-lab`): `docs/MIGRATION-STATE.md`
- App & Helm (`Piggies-VetPharma-Track`): `docs/MIGRATION-STATE.md`

---

## 1. Phase Progress Summary

| Phase | Name | Status | Summary |
| ----- | ---- | ------ | ------- |
| **0** | Topology Redesign & Recovery | **In progress (~60%)** | `cp-03`/`cp-02`/`worker-03` retired from K8s & etcd; `worker-04`/`05` drained only; `nfs-csi` provisioner running (rev 5 failed); PVE ACLs updated; etcd snapshot not yet copied off `cp-01`; `worker-01`/`02` not yet migrated/resized; `k8s-ha` Terraform apply not yet run |
| **1** | ESO, Argo CD & Preprod Parallel-Run | **Blocked / Not started** | Waiting on Phase 0 completion **and** preprod DB recovery decision (operator left preprod down); no `argocd` or `external-secrets` namespace; `papita-eso` not in `stacks/aws-bootstrap` |
| **2** | Prod Adoption & Shadow Validation | **Not started** | Prod (`piggies-vetpharma`, Helm rev `88`) remains on push CI (`papita-helm-deploy.yml`) |
| **3** | Retire Push Pipeline | **Not started** | Cannot start until Phase 2 is green |

---

## 2. Critical Code vs. Live State Gap (`k8s-ha` Terraform)

PR [#120](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/120) (`cluster-facts`) and PR [#121](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/121) (`k8s-ha` `1×CP + 2×20G` `full` default) merged to `main` on `2026-12-04`, **but their `atlantis-apply` workflow runs (`47371737239` and `47372038590`) failed on `misc-core` (`skopeo copy` DNS/OCI pull failure) before `k8s-ha` or `k8s-monitor` executed.** No subsequent `atlantis-apply` has targeted `k8s-ha`.

- **`main` HCL code** describes the target (`1×` CP `4c/4G` on `pve-001` `local-lvm`, `2×` PVE-HA workers `8c/20G` on `pve-003` and `6c/20G` on `pve-004`).
- **Live S3 state (`clients/k8s-ha/lab/terraform.tfstate`) and Proxmox** still hold the pre-redesign VMs (`242`–`249`).
- **Important before applying:** Roll the `worker-01` (`245`) and `worker-02` (`246`) migration and resize **one node at a time** before `atlantis apply`, or inspect a fresh CI `plan-live (k8s-ha)` first so Terraform does not restart both workers simultaneously (full prod outage) or unexpectedly recreate `242`/`245`/`246`.

---

## 3. Verified Live State (`2026-12-06`)

### 3.1 Proxmox Cluster (`pvecm-oldtimers`, PVE `9.2.2`)

- **Nodes:** `pve-001` (`.101`), `pve-003` (`.103`), `pve-004` (`.104`) all `online` and quorate with QDevice (`172.16.0.99:5403`). HA `shutdown_policy = freeze` (`LRM` active on all 3 nodes).
- **Keepers on `pve-001`:** `CT 230` (`misc-core-postgres`, `truenas-nfs-main`, running), `CT 231` (`k8s-monitor`, `truenas-nfs-main`, running), `CT 232` (`papita-lab-runner`, `local-lvm`, running). `VM 9000` template on `pve-001`.
- **Stale guest still present:** `VM 1001` (`stopped` on `pve-004`).
- **Token ACLs (`svcpve@pve`):**
  - Cleared `/vms/242`–`/vms/246` `MCPGuestAgentFileRead` overrides (`svcpve@pve!cursor` now lists all `13` guests).
  - Created role `MCPGuestAgentExec` (`VM.GuestAgent.Unrestricted`), granted on `/vms/242` only (`propagate=0`) to both `svcpve@pve` and `svcpve@pve!cursor`.
  - Enabled `privsep=1` on `cursor` and `antigravity` tokens (`antigravity` pinned to `MCPAgent` + `MCPAgentRead` at `/`; no exec on `/vms/242`).
  - Backups saved on `pve-001`: `/root/acl-backup-20261206-*` and `/root/roles-backup-20261206-*`.

### 3.2 Kubernetes Cluster (`k8s-ha`, v1.32.0, API VIP `172.16.30.10:6443`)

| VMID | Guest / Node | PVE Node (Live) | PVE Status / Alloc | K8s / etcd Status | Next Action |
| ---: | ------------ | --------------- | ------------------ | ----------------- | ----------- |
| `242` | `k8s-cp-01` | `pve-001` | `running`, `2c / 4 GiB` (`local-lvm`) | `Ready`, sole `etcd` member, `kube-vip` `.10` | Target HCL sets `4c / 4 GiB` (`max_relocate=0`); copy etcd snapshot off-box first |
| `243` | `k8s-cp-02` | `pve-003` | `running`, `2c / 4 GiB` | Removed from `etcd` & K8s (`kubelet` stopped) | Destroy via `k8s-ha` Terraform apply |
| `244` | `k8s-cp-03` | `pve-001` (rule `pve-004`) | `stopped` (HA `crm_state: error`) | Removed from `etcd` & K8s | Destroy via `k8s-ha` Terraform apply |
| `245` | `k8s-worker-01` | `pve-001` | `running`, `4c / 8 GiB` | `Ready` | Rolling drain → move `pve-001 → pve-003` → resize `8c / 20 GiB` → uncordon |
| `246` | `k8s-worker-02` | `pve-003` | `running`, `4c / 8 GiB` | `Ready` | Rolling drain → move `pve-003 → pve-004` → resize `6c / 20 GiB` → uncordon |
| `247` | `k8s-worker-03` | `pve-004` | `running`, `6c / 12 GiB` | Retired (`kubelet` stopped, Node deleted) | Destroy via `k8s-ha` Terraform apply (returns when 4th PVE node joins) |
| `248` | `k8s-worker-04` | `pve-004` | `running`, `6c / 12 GiB` | `Ready,SchedulingDisabled` (drained) | `kubeadm reset -f`, stop `kubelet`, `kubectl delete node`, then Terraform destroy |
| `249` | `k8s-worker-05` | `pve-003` | `running`, `6c / 12 GiB` | `Ready,SchedulingDisabled` (drained) | `kubeadm reset -f`, stop `kubelet`, `kubectl delete node`, then Terraform destroy |

**Single-CP & etcd backup warning:**

- `etcd` now has **1 member (`k8s-cp-01`)** — zero control-plane fault tolerance.
- Verified snapshot `/var/lib/etcd/pre-phase0-20261206.db` (`18.7 MB`, SHA-256 `c5d3ba5cf90aaf08f6c75cf89cc93c7f12214f588c76b11c88dfac35066801e0`) exists **on `k8s-cp-01` only**. Copy off-box to `truenas-nfs-logs` is blocked on SSH public key authorization to `172.16.30.21` (`ubuntu` user).
- Workstation `~/.papita-backups/phase0/pre-phase0-20261206.db` is an empty `0`-byte placeholder left over from a failed copy attempt (delete safely).
- Recurring `etcdctl snapshot save` cron to `truenas-nfs-logs` is not yet installed.

### 3.3 Addons, Workloads, and Live `kubectl` Drift

- **`nfs-csi`:** Provisioner Pod is `Running` and binding PVCs (`hatchet-lite-config`, `k8s-public-gw-state`, `nfs-csi-smoke`) after rolling back to rev `2` template. Helm release metadata still records rev `5` as `failed` due to immutable fields on `pv-nfs-csi-nfs-subdir-external-provisioner`.
- **`ingress-nginx`:** `2/2` controller pods across `k8s-worker-01` and `k8s-worker-02` (VIP `172.16.30.50`). **Live drift:** patched manually (`replicas=2` + `topologySpreadConstraints` on `kubernetes.io/hostname`); persist in hub addon manifests.
- **`envoy-gateway-system` / `tailscale`:** Gateway `public` programmed on `172.16.30.51`; `k8s-public-gw` (`2/2`) and `piggies-preprod-ts` (`2/2`) running.
- **`orchestrator` (`hatchet-lite`):** `1/1 Running` on `k8s-worker-01`, connected to `hatchet` DB on `CT 230`.
- **`piggies-vetpharma` (prod, Helm rev `88`, image `1.41.0`):** Healthy (`backend 2/2`, `frontend 1/1`, `redis 1/1`, `worker-heavy 1/1`, `worker-realtime 1/1`), backed by `CT 230` (`172.16.20.10`). Public edge `https://piggies.agroinversionesrbsas.com` healthy. **Live drift:** `backend` scaled manually `1→2` and `frontend` `nodeSelector` (`k8s-worker-03`) removed via `kubectl`.
- **`piggies-vetpharma-preprod` (preprod, Helm rev `95`, image `preprod-c11de3462abe`):** **Degraded / intentionally left down** per operator instruction. During worker drain (`--delete-emptydir-data`), its in-cluster Postgres `emptyDir` (`persistence.enabled=false`) was wiped. A Dec 4 prod dump was partially restored (`pg_restore` exited `1` at TOC `4859`: `role "piggies_app" does not exist`; `alembic_version` `0107_receipt_ai_feedback_detach_import`; `pg_hba.conf` loopback-only), leaving `backend` `0/1` (`GET /health/ready` `503`).
- **Argo CD / ESO / AWS:** No `argocd` or `external-secrets` namespace in K8s; `papita-eso` IAM user and `ssm:GetParameter*`/`kms:Decrypt` boundary additions are not yet in `stacks/aws-bootstrap/infra/main.tf`; Piggies chart changes (`migrate-job.yaml`, `smoke-job.yaml`, `external-secrets.yaml`, `values.*.image.yaml`) have not started.

---

## 4. Ordered Remaining Work

1. **Finish etcd protection (Phase 0 prereq):** Copy `/var/lib/etcd/pre-phase0-20261206.db` off `k8s-cp-01` to `truenas-nfs-logs`, verify SHA-256 `c5d3ba5c…01e0`, remove local `0`-byte `~/.papita-backups/phase0/pre-phase0-20261206.db`, and install recurring etcd backup cron.
2. **Retire `worker-04` (`248`) and `worker-05` (`249`) in K8s:** Run `kubeadm reset -f` + stop `kubelet` + `kubectl delete node` for both.
3. **Rolling migrate & resize `worker-01` (`245`) and `worker-02` (`246`):** One at a time (drain → move to target PVE host `pve-003`/`pve-004` → resize `8c/20G` and `6c/20G` → uncordon) so `k8s-ha` stays online without a simultaneous worker restart.
4. **Verify `plan-live (k8s-ha)` and apply Terraform:** Open a PR touching `stacks/k8s-ha/infra` (so CI runs `plan-live (k8s-ha)`), verify the plan only destroys `243/244/247/248/249` and adopts `242/245/246` cleanly (plus note `cp-01` `2c→4c` CPU change and `VM 1001` removal), then run `atlantis apply`. Persist `ingress-nginx` / `backend` / `frontend` `kubectl` drift and clean up `nfs-csi` Helm state.
5. **Phase 1 (with preprod scope decision):** Apply `stacks/aws-bootstrap` (`papita-eso` + SSM boundary), seed SSM parameters, install ESO + Argo CD, sync `k8s-monitor` Prometheus scrape jobs (and drop `.102`), prepare Piggies chart, and decide whether to recover preprod Postgres before enabling the `piggies-preprod` Argo `Application` or proceed to Phase 2 (`piggies-prod` manual sync) with preprod paused.

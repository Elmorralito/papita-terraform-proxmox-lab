# Compose-on-PVE Migration State

> **Superseded (2026-12-21).** Epic [#127](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/127) is no longer the active direction. Argo CD Phases 1–3 are replaced by Compose-on-PVE. Keep only Phase 3 hygiene (revoke the push service account and kubeconfig). No new Argo CD or ESO work. **Decommission path:** do not expand `clients.registry` / `stacks.registry` for Argo; CT-SYNC (`argocd-sync-runner`), Argo apps, and ESO stay only until P5 destroy (separate approvals). Active plan: [docs/research/compose-pve-hub-migration-strategy.md](./research/compose-pve-hub-migration-strategy.md) (decision D2) and [docs/research/compose-pve-migration-guide.md](./research/compose-pve-migration-guide.md). Owner accepted Piggies prod disruption for the K8s decommission.

**Current Compose-on-PVE state (2026-12-29):** **P2 complete (Piggies prod); P5 infra destroyed & reconciled.** Cluster 5/5 online, quorate, HA `freeze`. All Compose guests are `running` and HA `started` on their target nodes: `CT 260` (`edge-a`, `pve-001`), `CT 261` (`edge-b`, `pve-003`, Caddy cloned & `active`), `CT 262` (`hatchet`, `pve-004`), `CT 263` (`smm`, `pve-003`, LAN/Tailscale-only — deferred by owner decision), `CT 264` (`piggies-prod`, `pve-002`). **`Piggies` prod (`v2.4.2`) is live and healthy** at `https://piggies.agroinversionesrbsas.com/login` (`HTTP/2 200` via CloudFront → Caddy `CT 260` → `http://172.16.20.64:3000`). Automated Caddyfile sync (`ansible/edge-gw/sync-caddy.yml` + `edge-gw-caddy-sync.yml`, `#243`/`#244`) is verified green on both `edge-a` and `edge-b` (run `52548683409`). K8s (`VM 242`/`245`/`246`), `k8s-monitor` (`CT 231`), and `argocd-sync-runner` (`CT 233`) are destroyed and removed from Terraform (`#239`, `#241`). `edge-gw` (`#52545773927`) and `hatchet` (`#52547526741`) Terraform states are reconciled. **Remaining P5 hygiene:** `papita-proxmox-lab` stale script/doc refs (`231`/`242`/`245`/`246`/`172.16.30.*`), optional TrueNAS/AWS/Tailscale cleanup (`k8s-csi`, `papita-eso`, `ARGOCD_*`, stale tags), and CD tag-dispatch follow-ups (`Piggies-VetPharma-Track#335`, `save-ma-money#322`).

**Archival snapshot:** `2026-12-06 ~22:50 UTC` (`17:50 ET`) — Argo CD / `k8s-ha` tracker below is historical.
**Tracking epic:** [#127](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/127) — **superseded**
**Design & target plan (archival):** [docs/research/argocd-gitops-and-topology-redesign.md](./research/argocd-gitops-and-topology-redesign.md)
**Companion state docs:**

- PVE Ops & MCP (`papita-proxmox-lab`): `docs/MIGRATION-STATE.md`
- App & Helm (`Piggies-VetPharma-Track`): `docs/MIGRATION-STATE.md`

---

## 1. Phase Progress Summary

| Phase | Name                                | Status                        | Summary                                                                                                                                                                                                                                            |
| ----- | ----------------------------------- | ----------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **0** | Topology Redesign & Recovery        | **Complete**                  | `1×CP (4c/4G)` on `pve-001` + `2×20G` PVE-HA workers (`pve-003`/`pve-004`); `243`/`244`/`247`/`248`/`249` destroyed; `nfs-csi` rev 2 deployed; off-box `etcd` backup + 6h cron live; `k8s-ha` Terraform reconciled (`#129`)                        |
| **1** | ESO, Argo CD & Preprod Parallel-Run | **Complete (preprod paused)** | `aws-bootstrap` (`papita-eso`) applied; ESO `0.14.4` (`aws-ssm-lab` Valid) + `/papita/lab/*` SSM params seeded; Argo CD `v3.6.4` (`10.20.4`) + CT 231 Prometheus scrapes `up`; preprod intentionally paused until DB recovery                      |
| **2** | Prod Adoption & Shadow Validation   | **Complete**                  | `papita-argocd-lab` GitHub App loaded; `piggies-prod` synced via manual Argo CD sync at `1.43.0` (`Synced / Healthy`); `public-edge-smoke.yml` green                                                                                               |
| **3** | Retire Push Pipeline                | **In progress**               | Hub `dispatch-helm-deploy.yml`, `client-helm-deploy.workflow.yml`, and `rbac-piggies.yaml` removed; `reusable-helm.yml` narrowed to `use_fixture=true` lint/template; pending live `github-deploy-piggies` SA & `PAPITA_K8S_KUBECONFIG` revocation |

---

## 2. Critical Code vs. Live State Gap (`k8s-ha` Terraform)

PR [#120](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/120) (`cluster-facts`) and PR [#121](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/121) (`k8s-ha` `1×CP + 2×20G` `full` default) merged to `main` on `2026-12-04`, **but their `atlantis-apply` workflow runs (`47371737239` and `47372038590`) failed on `misc-core` (`skopeo copy` DNS/OCI pull failure) before `k8s-ha` or `k8s-monitor` executed.** No subsequent `atlantis-apply` has targeted `k8s-ha`.

- **`main` HCL code** describes the target (`1×` CP `4c/4G` on `pve-001` `local-lvm`, `2×` PVE-HA workers `8c/20G` on `pve-003` and `6c/20G` on `pve-004`).
- **Live S3 state (`clients/k8s-ha/lab/terraform.tfstate`) and Proxmox** still hold the pre-redesign VMs (`242`–`249`).
- **Important before applying:** Roll the `worker-01` (`245`) and `worker-02` (`246`) migration and resize **one node at a time** before `terraformer apply`, or inspect a fresh CI `plan-live (k8s-ha)` first so Terraform does not restart both workers simultaneously (full prod outage) or unexpectedly recreate `242`/`245`/`246`.

---

## 3. Verified Live State (`2026-12-06`)

### 3.1 Proxmox Cluster (`pvecm-oldtimers`, PVE `9.2.2`)

- **Nodes & host RAM headroom (`pve_get_node_status`):**
  - `pve-001` (`.101`): `online`, `31.04 GiB` physical (`10.97 GiB` used, **`20.07 GiB` available**).
  - `pve-003` (`.103`): `online`, `31.09 GiB` physical (`11.07 GiB` used, **`20.02 GiB` available**). Currently runs `243` (`cp-02`, `4 GiB` live config), `246` (`worker-02`, `8 GiB`), and `249` (`worker-05`, `12 GiB`).
  - `pve-004` (`.104`): `online`, `31.03 GiB` physical (`6.61 GiB` used, **`24.42 GiB` available**). Currently runs `247` (`worker-03`, `12 GiB`) and `248` (`worker-04`, `12 GiB`).
  - **Ordering impact:** Resizing `245`/`246` to `20 GiB` **before** stopping `243`/`247`/`248`/`249` risks host RAM overcommit on `pve-003` and `pve-004`. Retire and stop `243`/`247`/`248`/`249` first (~36 GiB guest RAM reclaimed).
  - All three nodes are quorate with QDevice (`172.16.0.99:5403`); HA `shutdown_policy = freeze` (`LRM` active on all 3 nodes).
- **Keepers on `pve-001`:** `CT 230` (`misc-core-postgres`, `truenas-nfs-main`, running), `CT 231` (`k8s-monitor`, `truenas-nfs-main`, running), `CT 232` (`papita-lab-runner`, `local-lvm`, running). `VM 9000` template on `pve-001`.
- **Stale guest still present:** `VM 1001` (`stopped` on `pve-004`).
- **TrueNAS NFS backup mount:** `truenas-nfs-logs` (`172.16.0.236:/mnt/main_data_storage/logs`) is already mounted on `pve-001` at `/mnt/pve/truenas-nfs-logs` (including `papita-k8s-maintenance/`).
- **Token ACLs (`svcpve@pve`):**
  - Cleared `/vms/242`–`/vms/246` `MCPGuestAgentFileRead` overrides (`243`–`246` and `CT 230` are now visible to `pve_list_guests`).
  - Created role `MCPGuestAgentExec` (`VM.GuestAgent.Unrestricted`), granted on `/vms/242` only (`propagate=0`) to both `svcpve@pve` and `svcpve@pve!cursor`.
  - **Caught ACL masking quirk on `VM 242`:** Because `svcpve@pve` now has an explicit `/vms/242` ACL entry (`MCPGuestAgentExec` only), it masks `MCPAgentRead` inherited from `/` on `/vms/242` for all `privsep=1` tokens on `svcpve@pve`: `pve_get_guest_config` on `242` returns `HTTP 403 (/vms/242, VM.Audit)` and `pve_list_guests` via `svcpve@pve!antigravity` returns `12` guests (`242` hidden). Grant `MCPAgentRead` on `/vms/242` to user `svcpve@pve` (and to `svcpve@pve!cursor` if `pve_get_guest_config` is needed on `242`).
  - Enabled `privsep=1` on `cursor` and `antigravity` tokens (`antigravity` pinned to `MCPAgent` + `MCPAgentRead` at `/`; no exec on `/vms/242`).
  - Backups saved on `pve-001`: `/root/acl-backup-20261206-*` and `/root/roles-backup-20261206-*`.

### 3.2 Kubernetes Cluster (`k8s-ha`, v1.32.0, API VIP `172.16.30.10:6443`)

|  VMID | Guest / Node    | PVE Node (Live)            | PVE Status / Alloc                           | K8s / etcd Status                             | Next Action                                                                                                     |
| ----: | --------------- | -------------------------- | -------------------------------------------- | --------------------------------------------- | --------------------------------------------------------------------------------------------------------------- |
| `242` | `k8s-cp-01`     | `pve-001`                  | `running`, `2c / 4 GiB` (`local-lvm`)        | `Ready`, sole `etcd` member, `kube-vip` `.10` | Target HCL sets `4c / 4 GiB` (`max_relocate=0`); copy etcd snapshot off-box first                               |
| `243` | `k8s-cp-02`     | `pve-003`                  | `running`, `2c / 4 GiB`                      | Removed from `etcd` & K8s (`kubelet` stopped) | Destroy via `k8s-ha` Terraform apply                                                                            |
| `244` | `k8s-cp-03`     | `pve-001` (rule `pve-004`) | `stopped` (HA `crm_state: error`)            | Removed from `etcd` & K8s                     | Destroy via `k8s-ha` Terraform apply                                                                            |
| `245` | `k8s-worker-01` | `pve-001`                  | `running`, `4c / 8 GiB` (`truenas-nfs-main`) | `Ready` (`1195m` CPU / `1714 MiB` req)        | Drain second (holds prod singletons) → HA move `pve-001 → pve-003` → resize `8c / 20 GiB` → uncordon            |
| `246` | `k8s-worker-02` | `pve-003`                  | `running`, `4c / 8 GiB` (`truenas-nfs-main`) | `Ready` (`860m` CPU / `1850 MiB` req)         | Drain **first** → HA move `pve-003 → pve-004` → resize `6c / 20 GiB` → uncordon                                 |
| `247` | `k8s-worker-03` | `pve-004`                  | `running`, `6c / 12 GiB`                     | Retired (`kubelet` stopped, Node deleted)     | Stop in PVE HA first to free RAM, then destroy via `k8s-ha` Terraform apply (returns with 4th PVE node)         |
| `248` | `k8s-worker-04` | `pve-004`                  | `running`, `6c / 12 GiB`                     | `Ready,SchedulingDisabled` (drained)          | `kubeadm reset -f`, stop `kubelet`, `kubectl delete node`, stop in PVE HA before worker resize, then TF destroy |
| `249` | `k8s-worker-05` | `pve-003`                  | `running`, `6c / 12 GiB`                     | `Ready,SchedulingDisabled` (drained)          | `kubeadm reset -f`, stop `kubelet`, `kubectl delete node`, stop in PVE HA before worker resize, then TF destroy |

**Single-CP, etcd backup, and rolling-worker warnings:**

- `etcd` now has **1 member (`k8s-cp-01`)** — zero control-plane fault tolerance.
- Verified snapshot `/var/lib/etcd/pre-phase0-20261206.db` (`18.7 MB`, SHA-256 `c5d3ba5cf90aaf08f6c75cf89cc93c7f12214f588c76b11c88dfac35066801e0`) exists **on `k8s-cp-01` only**.
- **SSH access mismatch:** `stacks/k8s-ha/infra/main.tf` & `variables.tf` set `ansible_user = "k8sadmin"` and `/home/nkwn/.ssh/id_ed25519.pub` (`CT 232` `papita-lab-runner`), while `pve_get_guest_config` on `245`/`246` shows `ciuser = ubuntu` (`cicustom`) and Mac `~/.ssh/id_ed25519_*` keys fail `Permission denied (publickey)` on `ubuntu@172.16.30.21` and `ubuntu@172.16.30.32`. Off-box copy to `/mnt/pve/truenas-nfs-logs/papita-k8s-maintenance/` is waiting on confirming the active SSH user/key on `.21` (e.g., `k8sadmin`, `CT 232` runner key, or console-added key).
- Workstation `~/.papita-backups/phase0/pre-phase0-20261206.db` is an empty `0`-byte placeholder left over from a failed copy attempt (delete safely).
- Recurring `etcdctl snapshot save` cron to `truenas-nfs-logs` is not yet installed.
- **Worker storage, HA rules, and rolling fit:** Both `245` (`worker-01`) and `246` (`worker-02`) store disks on shared `truenas-nfs-main` and carry PVE HA node-affinity rules (`k8s-worker-245` prefers `pve-001`, `k8s-worker-246` prefers `pve-003`), so moving and offline-resizing requires updating PVE HA state/rules (`ha-manager`) rather than only `qm migrate`. Combined pod requests fit on a single `8 GiB` worker (`3564 MiB / 8029 MiB` allocatable; live RAM `2107 MiB + 2656 MiB`), but `worker-01` currently holds all prod singletons (`frontend`, `redis`, `k8s-public-gw`, `envoy`, `hatchet-lite`) while `worker-02` holds `worker-heavy`, `worker-realtime`, and `nfs-csi`. Moving & resizing **`worker-02` (`246`) to `pve-004` (`6c/20 GiB`) first** ensures `worker-01` drains once onto a `20 GiB` node.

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

1. **Finish etcd protection (Phase 0 prereq):** Resolve `k8s-cp-01` SSH access (`k8sadmin` vs `CT 232` `nkwn` key vs console key), copy `/var/lib/etcd/pre-phase0-20261206.db` off `k8s-cp-01` to `/mnt/pve/truenas-nfs-logs/papita-k8s-maintenance/` (on `pve-001` / TrueNAS), verify SHA-256 `c5d3ba5c…01e0`, remove local `0`-byte `~/.papita-backups/phase0/pre-phase0-20261206.db`, and install recurring etcd backup cron. _(Also restore `MCPAgentRead` on `/vms/242` for user `svcpve@pve` — and `svcpve@pve!cursor` if needed — so `242` is visible in `pve_list_guests` / `pve_get_guest_config` alongside `pve_guest_exec`.)_
2. **Retire & stop `worker-04` (`248`), `worker-05` (`249`), `cp-02` (`243`), and `worker-03` (`247`) first:** Run `kubeadm reset -f` + stop `kubelet` + `kubectl delete node` for `248`/`249`, then stop `243`/`247`/`248`/`249` in PVE HA so `pve-003` and `pve-004` reclaim ~36 GiB guest RAM before any `20 GiB` worker resize.
3. **Rolling migrate & resize `worker-02` (`246`) first, then `worker-01` (`245`):** Drain `worker-02` → update PVE HA rule/state & move `pve-003 → pve-004` → resize `6c / 20 GiB` → start & uncordon → then drain `worker-01` (prod singletons move once onto a `20 GiB` node) → HA move `pve-001 → pve-003` → resize `8c / 20 GiB` → start & uncordon.
4. **Verify `plan-live (k8s-ha)` and apply Terraform:** Open a PR touching `stacks/k8s-ha/infra` (so CI runs `plan-live (k8s-ha)`), verify the plan only destroys `243/244/247/248/249` and adopts `242/245/246` cleanly (plus note `cp-01` `2c→4c` CPU change and `VM 1001` removal), then run `terraformer apply`. Persist `ingress-nginx` / `backend` / `frontend` `kubectl` drift and clean up `nfs-csi` Helm state.
5. **Phase 1 (with preprod scope decision):** Apply `stacks/aws-bootstrap` (`papita-eso` + SSM boundary), seed SSM parameters, install ESO + Argo CD, sync `k8s-monitor` Prometheus scrape jobs (and drop `.102`), prepare Piggies chart, and decide whether to recover preprod Postgres before enabling the `piggies-preprod` Argo `Application` or proceed to Phase 2 (`piggies-prod` manual sync) with preprod paused.

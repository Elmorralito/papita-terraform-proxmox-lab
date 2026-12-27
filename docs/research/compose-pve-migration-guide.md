# Migration guide: Kubernetes and Argo CD to Compose on Proxmox guests

> **Status: in progress (P-1 / H0).** Reading order for people who are new to this program. It summarises
> `compose-pve-hub-migration-strategy.md` (hub work, phases H0 to H6) and
> `compose-gitops-agent-spike.md` (app delivery spike). The cross-repo plan lives in
> `docs/architecture/compose-pve-delivery-plan.md` in the framework repo (phases P-1 to P5).
> Placeholders: `node-1`..`node-4`, `CT-PG`, `CT-MON`, `CT-RUNNER`, `CT-SYNC`, `CT-HATCHET`,
> `CT-EDGE-A/B`, `CT-SMM`, `PIGGIES_PROD`. Real addresses and IDs stay in
> `modules/cluster-facts` and live state.
>
> **Out of scope (2026-12-21):** Piggies preprod. Do not create `CT-PREPROD`. Ignore the existing
> K8s preprod environment until P5.
>
> **Current state (live read 2026-12-26 20:59 UTC):** P-1 gate is closed and G0 is signed. The cluster is 5/5,
> quorate, QDevice connected, HA `shutdown_policy=freeze`. Each node has one quorum vote.
> After the 2026-12-26 reboot, guests `CT-PG`, `CT-MON`, `CT-RUNNER`, `CT-SYNC`, CT 234 and the
> three K8s VMs are running again. NFS on `pve-001` is active. No Compose app, edge, or Hatchet
> guest exists. HA NFS guest disks use `main_data_storage/pve` (share 12) with host ACLs that
> include all five PVE nodes. USB shares 9-11 remain. Logs stay on `main_data_storage/logs`.
> Root share 5 stays for K8s CSI until P5. Unmanaged dataset `config-restore-drill` was not in
> the live dataset list. P0 shipped in the framework as v0.4.0. The 7-day baseline is deferred
> to a later phase. P1 through P5 have not started. H1 stubs exist with `manage=false`. PR plans
> skip S3 state. Git `last_verified` is 2026-12-26. 2026-12-24 and 2026-12-26 `plan-live` on `main`
> showed no changes for `misc-core`, `k8s-ha` and `k8s-monitor` (post-recovery proof:
> [Actions run 52011190829](https://github.com/Elmorralito/papita-terraform-proxmox-lab/actions/runs/52011190829)).
> Operator checklist: `docs/compose-pve-stabilize.md` in `papita-proxmox-lab`.

## 1. The target in one picture

```
Git ──► Terraform/OpenTofu (Terraformer) ──► guests, ISOs, pools, ACLs, firewall, HA rules,
                                           shared services (CT-PG, CT-HATCHET, edge-gw),
                                           AWS edge (CloudFront, relay, Cognito, IAM, SSM)
Git ──► Ansible (check mode on a schedule) ─► guest OS baseline (Docker pin, packages, users)
Git ──► app delivery (doco-cd or push reconcile) ─► Compose stacks of Piggies and save-ma-money
CT-MON ──► status and health (Prometheus, alerts, Uptime Kuma)
PVE HA ──► node failure; restart policy and healthchecks ──► process and service failure
```

Rules that never change:

- Terraform owns infrastructure and AWS edge. Ansible owns the guest baseline. Apps are delivered
  from `release/<env>` bundles with digest-pinned images.
- Detect drift everywhere; auto-correct only stateless, reversible services. Stateful services
  (Postgres, Redis, Hatchet) are detect, alert, approve.
- Every apply, destroy, commit to a shared branch, push and workflow edit needs an explicit yes.
- Strangler order: new pieces go in front of the old stack first; K8s stays warm until P5.

## 2. Where we are, and what is left in P-1

Live 2026-12-26 20:59 UTC. Use this table before the first-week list.

| Area               | Done                                                                                                                                                                                                                                     | Still open                                                                                                                                                                  |
| ------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Cluster / HA       | 5/5 online, quorate, QDevice connected, freeze, one vote per node, idle LRMs on `pve-002` and `pve-005`. G0 signed earlier; 2026-12-26 20:59 UTC still quorate after reboot recovery                                                     | Nightly sleep stays suspended                                                                                                                                               |
| Guests             | Core CTs 230-233, CT 234, and the three K8s VMs running after the 2026-12-26 reboot; Compose / edge / Hatchet absent. Guest disks sit on `truenas-nfs-pve`                                                                               | Root NFS share 5 stays until `k8s-csi` no longer needs it                                                                                                                   |
| NAS pools          | `core-components`, `main_data_storage` (internal 1.8 TiB mirror) and `usb_snapshots` ONLINE                                                                                                                                              | `config-restore-drill` was absent from the 2026-12-26 dataset list; confirm destroy                                                                                         |
| NFS                | Shares 5, 8-12 use host ACLs for the five PVE nodes; share 5 also allows the K8s workers                                                                                                                                                 | Retire the root export after CSI is gone                                                                                                                                    |
| Terraform          | TrueNAS stack applied; pve-005 NFS ACL apply completed on PR #177. 2026-12-24 and 2026-12-26 `plan-live` on `main` showed no guest changes. Git `last_verified` is 2026-12-26; spokes overlay that date because hub-lab stays plan-only  | Terraformer live plan still defaults `manage=false` until spike apply                                                                                                       |
| Snapshots / copies | Snapshot tasks restored; USB replicas succeeding; Postgres restore drill passed; config Cloud Backup wrote S3; scratch destroy confirmed. Disks ONLINE, zero ZFS errors, no SMART/disk WARNING. 7-day baseline deferred to a later phase | SMART counter refresh after MCP reload; SMTP ([issue 168](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/168)) deferred until post-migration follow-ups |
| Later phases       | Direction locked: Compose on PVE, preprod skipped; P0 framework v0.4.0 shipped                                                                                                                                                           | Spike, P1 guests, P2/P4 cutovers, P5 retire                                                                                                                                 |

First-week items that are already done: H0 facts merge and node-2 HA membership (PR #154). Still
do the P-1 blockers in section 3 before the spike.

## 2a. First week (original onboarding)

Do these in order. None of them changes a live guest.

1. **Review PR #148.** It holds the strategy, the spike plan, the spike stack and the module
   inputs. Merge with `merge no apply`.
2. **Confirm cluster facts, read-only.** `pvecm status`, HA status, free RAM per node. Confirm
   the node-2 address that H0 assumed. Record the date in `last_verified`.
3. **Plan the existing stacks on `main`** (`workflow_dispatch` of `terraform.yml`) and confirm zero
   guest changes. PR live plans skip S3 state, so they cannot replace this check.
4. **Close the P-1 items that block everything else** (section 3, step P-1).
5. **Run the spike** (section 4) before building any app guest.

## 3. Step by step

Each step lists the owner repo, the gate, and the rollback. Phase names match the strategy
document (H) and the delivery plan (P).

### P-1 / H0: Foundation and facts

| #   | Task                                                                                                                                                                                                                                                                                                                                                                                                                    | Repo      | Gate                                                              |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------- | ----------------------------------------------------------------- |
| 1   | Confirm 5-node membership, votes, HA state, capacity (read-only MCP). 2026-12-26: five nodes, one vote each, QDevice connected                                                                                                                                                                                                                                                                                          | hub       | none (read-only)                                                  |
| 2   | Merge the H0 facts change; live plan shows zero guest diffs                                                                                                                                                                                                                                                                                                                                                             | hub       | Terraformer plan, approval                                        |
| 3   | Core guest roots moved to `truenas-nfs-pve` (done 2026-12-23). Node-local `local-lvm` was not the chosen placement                                                                                                                                                                                                                                                                                                      | hub       | done                                                              |
| 3b  | NAS pool roles (done live 2026-12-22): HA NFS stays off `core-components`. `main_data_storage` is the internal 1.8 TiB mirror and still holds HA NFS plus `k8s-csi`. `usb_snapshots` is the USB 3.6 TiB pool with ISO/CT/OCI children and shares 9-11. Does not replace tier 1                                                                                                                                          | lab, ops  | done (destroy/recreate after NAS-write yes)                       |
| 3c  | USB landing zone: `stacks/truenas/infra` adopts USB ISO/CT/OCI datasets, snapshot replica datasets, local snapshot replication, USB shares 9-11, the ISO split cron, and periodic snapshot tasks. Logs stay on `main_data_storage`. PVE media and ISO mount USB. This change retires the old main CT and OCI datasets and shares 6-7 on apply; share 8 keeps exporting logs from main. Apply only after a reviewed plan | lab, ops  | Terraformer plan/apply after human review                         |
| 3d  | Dedicated `main_data_storage/pve` dataset (64K) and NFS host ACLs are declared in `stacks/truenas/infra`. Live guest disks are on PVE storage `truenas-nfs-pve`. Retire the root export once `k8s-csi` no longer depends on it                                                                                                                                                                                          | lab, ops  | Terraformer plan/apply after human review; disk moves in a window |
| 4   | Verify backups: fresh CT-PG backup, WAL archive plan, restore drill                                                                                                                                                                                                                                                                                                                                                     | hub, ops  | human sign-off                                                    |
| 5   | Capture a 7-day baseline (latency, error rate, resource use). Capture started 2026-12-23 18:10 UTC. 2026-12-24: finish the window in a later phase, before cutover comparison                                                                                                                                                                                                                                           | ops       | deferred                                                          |
| 6   | Inventory every K8s Secret the apps use; copy each to SSM or GitHub before P5                                                                                                                                                                                                                                                                                                                                           | hub, apps | checklist signed                                                  |
| 7   | Node-2 rejoin (done): apt, WoL MAC, HA affinity, facts PR #154. Node-2 is in `ha_nodes`                                                                                                                                                                                                                                                                                                                                 | ops       | done                                                              |

Rollback: revert the PR. No live resources change in this phase.

### H1: Module hardening (done in PR #148; live proof 2026-12-24)

| #   | Task                                                                                                                                                                      | Gate                     |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------ |
| 1   | `lxc-guest` and `qemu-guest` inputs (`keyctl`, `max_relocate`, `startup`, keys, HA values)                                                                                | done, offline tests pass |
| 2   | Live plans for every existing stack show zero changes. 2026-12-24 and post-recovery 2026-12-26 `plan-live` on `main`: `misc-core`, `k8s-ha`, `k8s-monitor` had no changes | done (plan-live)         |
| 3   | New `pve-firewall` module (security groups, IP sets), as `manage=false` stubs first                                                                                       | PR, plan                 |
| 4   | New `pve-access` module: pools, groups, roles, ACLs, one scoped token per environment                                                                                     | PR, plan                 |
| 5   | New `compose-guest` profile over the guest modules, pinned golden template                                                                                                | PR, plan                 |
| 6   | `ignore_changes` on `lxc-guest` `operating_system`: rejected 2026-12-26; `main` tracks template and OS type changes                                                       | decision recorded        |

### Spike (before any app guest)

Run the plan in `compose-gitops-agent-spike.md`:

1. Plan the throwaway guest from `stacks/spike-compose-agents` through Terraformer (sandbox number,
   `manage=true`). Show the plan, get approval, apply.
2. Build the golden template, prove Docker-in-LXC (`nesting=1,keyctl=1`), secret fetch before
   Docker, and a reconcile dry run. 2026-12-26: template `0.1.0` built; second guest proved
   Docker, C0, T17 and T18, then was destroyed. T16 retest on template `0.1.1` passed
   (`changed=0`) and that guest was destroyed. T15 restart-in-place HA passed; that
   guest was destroyed.
3. Run the 20-scenario matrix for the push reconcile and doco-cd. Record results in the spike doc.
4. Decide the app-delivery tool using the decision rules in the spike doc.
5. Destroy the spike guest in its own approved plan.

### H2 / H3: Registry, CI and secrets plumbing

1. Add `compose.clients.registry.yaml` and its schema with collision checks (VMID, IP, host).
2. Wire new stacks into `terraformer.yaml`, the stack registry and the client registry
   (workflow edits need your approval).
3. Add least-privilege IAM principals in `aws-bootstrap`: secret sync, DNS-01, backup writer.
   Seed their keys out of band; never in state or Git.
4. Add scheduled jobs: Terraform drift plan (`-detailed-exitcode`), Ansible `--check --diff`,
   Compose drift check. All read-only, all alert.

### H4 / P1: Platform guests (strangler order)

1. Firewall groups first, attached to nothing, then to the first guest. Keep a console-reachable
   rollback path.
2. **edge-gw (CT-EDGE-A/B):** build in front of the existing K8s ingress. Flip the relay upstream
   only after smoke tests, latency within baseline plus 10 percent, and a login pass.
   Rollback: point the relay back at the K8s gateway.
3. **CT-HATCHET:** same database and keysets, TLS in front, tokens re-issued per tenant.
   Rollback: stop CT-HATCHET, scale K8s Hatchet back up, keep old tokens until the soak ends.
4. **Compose guests per environment:** save-ma-money first, then prod, as separate Terraformer projects
   and state keys. Empty guests with Docker, reconcile, secret sync, `restart_in_place` HA. Do not
   create a preprod guest.
5. Ansible baseline applied to every guest; check mode must report zero changes before use.
6. CT-MON scrapes the new guests; dashboards and alerts exist before any cutover.

### P2 to P4: Per-app cutovers

For each app, the hub change is data only: one registry entry plus one route flip.

| Phase | App             | Window                  |
| ----- | --------------- | ----------------------- |
| P2    | save-ma-money   | first, lowest risk      |
| P3    | Piggies preprod | skipped, out of scope   |
| P4    | Piggies prod    | single announced window |

Per app:

1. Registry PR adds the guest, ingress, secrets and power class.
2. Deploy the live image digests to the new guest. Smoke directly against the guest, bypassing
   the edge.
3. Disable Argo auto-sync on the app so it cannot fight the change.
4. Hand over background workers: start the Compose workers, confirm they register, then scale the
   K8s workers to 0 within minutes (two writers must never overlap).
5. Flip the edge upstream. Watch error rate, p95, login, uploads and worker throughput for an hour.
6. Keep K8s frontend and backend scaled up for 24 hours as the warm rollback.
7. Prove the pipeline with the first real patch release through release, deploy and smoke.

Rollback until P5: flip the upstream back, scale K8s workers up, stop the Compose workers.

### P5 / H6: Soak and retire

1. Soak 7 to 14 days: K8s app deployments at 0, K8s VMs off but not destroyed. Run the drift
   checks, a restore drill and a failover drill.
2. Retire in this order, each as its own plan and approval, never batched:
   1. App repos: remove Helm and Argo files and workflows.
   2. Hub: remove the Helm connectors, then delete the Argo apps and ESO.
   3. Destroy `stacks/k8s-ha`, then CT-SYNC (`argocd-sync-runner`).
   4. Remove the ESO IAM user and policy.
   5. Clean the Tailscale tags; rename the public gateway tag last.
   6. Drop K8s scrape jobs and Argo alert rules.
   7. Snapshot, then remove the K8s datasets on TrueNAS.
3. Update `ARCHITECTURE.md` and the integration docs. Compare metrics with the baseline.
4. Schedule NAS tier 1 and tier 2 work in their own windows, never overlapping a cutover.

## 4. Decisions already made

- Direction: Compose on PVE guests; Argo CD and ESO get no new investment (epic superseded).
- Node 2 is a cluster member and a full HA member (rejoin items closed; PR #154).
- Guest bootstrap: golden `vztmpl` template, pinned per environment.
- One `compose-guests` stack split by environment, with its own state key per environment.
- Drift policy: detect everywhere, auto-correct only stateless services.
- Komodo, Portainer, native OCI app containers and PVE reconcilers are out of scope for now.

## 5. Open decisions

- doco-cd or the push reconcile for app delivery (decided by the spike).
- Whether Terraformer alpha drift remediation is ever enabled (default: no).
- Where `papita_transactions` and other shared databases are created (a human-approved change on
  CT-PG, not Terraform).
- When to revisit native OCI containers (watch the Proxmox Compose roadmap item).

## 6. Risks to keep in front of you

| Risk                                                 | Control                                                                    |
| ---------------------------------------------------- | -------------------------------------------------------------------------- |
| Two writers on one app (Argo and Compose)            | Disable auto-sync and hand over workers inside one window                  |
| HA loops on node-local disks                         | `max_relocate=0` for every guest on `local-lvm`                            |
| Firewall lockout                                     | Terraform owns groups and rules only; cluster options stay in the lab repo |
| Relay does not pick up new upstreams                 | Replace the instance in a window after a sandbox rehearsal                 |
| NAS outage takes every shared-storage guest          | Stateless guests on `local-lvm`; NAS-independent Postgres replica          |
| Capacity during the parallel run (about 22 GiB free) | Read-only capacity check before each new guest                             |
| Secrets exist only in K8s                            | Inventory and copy before P5                                               |
| Migrations cannot roll back                          | Keep schema changes outside the auto-correct path                          |

## 7. Definition of done

- Both apps run from Compose guests, delivered from `release/<env>`, with scheduled drift checks
  green for 7 to 14 days.
- Restore and failover drills passed on the new platform.
- K8s, Argo, ESO, CT-SYNC and their credentials are removed and their IAM and tags cleaned.
- Metrics are within the baseline; the architecture docs match reality.

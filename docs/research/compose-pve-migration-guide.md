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
> **Current state (live read 2026-12-23 03:00 UTC):** P-1 is open. The cluster is 4/4, quorate,
> QDevice connected, HA `shutdown_policy=freeze`. Guests `CT-PG`, `CT-MON`, `CT-RUNNER`, `CT-SYNC`
> and the three K8s VMs are running. No Compose app, edge, or Hatchet guest exists. Node-2 is a
> full HA member. HA NFS still sits on `main_data_storage`. That pool is now the internal 1.8 TiB
> mirror; `usb_snapshots` is the USB 3.6 TiB mirror with ISO/CT/OCI children, snapshot replica
> datasets, and USB shares 9-11. Logs stay on `main_data_storage/logs`. Snapshot replication tasks
> `usb-core-components`, `usb-main-data-storage`, and `usb-logs` are live. PR #156 merged the
> TrueNAS HCL; apply skipped that stack, so `main_data_storage/pve` and host ACLs are not live.
> PVE still mounts shares 6-8. P0 through P5 have not started.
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

Live 2026-12-23 03:00 UTC. Use this table before the first-week list.

| Area               | Done                                                                                                                                                                                                                                  | Still open                                                                                                                                                      |
| ------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Cluster / HA       | 4/4 online, quorate, QDevice connected, freeze, node-2 in HA affinity, LRM idle on node-2                                                                                                                                             | Nightly sleep still suspended until G0; QDevice vote count still needs `pvecm status`                                                                           |
| Guests             | Seven core/K8s guests running; Compose / edge / Hatchet absent                                                                                                                                                                        | Move `CT-RUNNER` and other NFS rootfs guests to `local-lvm` after an approved plan                                                                              |
| NAS pools          | `core-components` ONLINE stripe; `main_data_storage` ONLINE internal 1.8 TiB mirror; `usb_snapshots` ONLINE USB 3.6 TiB mirror with ISO/CT/OCI children and snapshot replicas                                                         | HA capacity is now ~1.8 TiB; leftover main CT/OCI datasets remain until PVE remount                                                                             |
| NFS                | Shares 5-8 export `/mnt/main_data_storage` and children; PVE still mounts those paths. USB shares 9-11 exist. Guest disks remain on the pool root at 128K. Shares still allow the lab `/16` with `maproot` root/root                  | Terraform now declares `main_data_storage/pve` plus host ACLs. Live apply, `truenas-nfs-pve`, disk moves, and root-export retirement still need a reviewed plan |
| Terraform          | PR #156 merged `stacks/truenas/infra` HCL that adopts USB datasets, replication, ISO share/cron, snapshot tasks, `pve` dataset, and host ACLs                                                                                         | Atlantis apply of PR #156 skipped TrueNAS; this stack still needs a reviewed plan and apply                                                                     |
| Snapshots / copies | Weekly scrubs 1/3/4 exist; staging dataset `core-components/nas-recreate-20261222` remains; live snapshot tasks restored for core weekly, main 8-hour/daily/weekly, logs daily/weekly; USB snapshot replicas finished their first run | Off-box/S3 copies and restore drill still open                                                                                                                  |
| Later phases       | Direction locked: Compose on PVE, preprod skipped                                                                                                                                                                                     | Spike, P0 framework release, P1 guests, P2/P4 cutovers, P5 retire                                                                                               |

First-week items that are already done: H0 facts merge and node-2 HA membership (PR #154). Still
do the P-1 blockers in section 3 before the spike.

## 2a. First week (original onboarding)

Do these in order. None of them changes a live guest.

1. **Review PR #148.** It holds the strategy, the spike plan, the spike stack and the module
   inputs. Merge with `merge no apply`.
2. **Confirm cluster facts, read-only.** `pvecm status`, HA status, free RAM per node. Confirm
   the node-2 address that H0 assumed. Record the date in `last_verified`.
3. **Let Terraformer plan the existing stacks** on the PR and confirm zero guest changes. This is the
   live zero-diff check that the offline comparison cannot replace.
4. **Close the P-1 items that block everything else** (section 3, step P-1).
5. **Run the spike** (section 4) before building any app guest.

## 3. Step by step

Each step lists the owner repo, the gate, and the rollback. Phase names match the strategy
document (H) and the delivery plan (P).

### P-1 / H0: Foundation and facts

| #   | Task                                                                                                                                                                                                                                                                                                                                                                                                                    | Repo      | Gate                                                              |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------- | ----------------------------------------------------------------- |
| 1   | Confirm 4-node membership, votes, HA state, capacity (read-only MCP)                                                                                                                                                                                                                                                                                                                                                    | hub       | none (read-only)                                                  |
| 2   | Merge the H0 facts change; live plan shows zero guest diffs                                                                                                                                                                                                                                                                                                                                                             | hub       | Terraformer plan, approval                                        |
| 3   | Move CT-RUNNER and other core guest roots to node-local `local-lvm` (NAS tier 0)                                                                                                                                                                                                                                                                                                                                        | hub       | approved plan                                                     |
| 3b  | NAS pool roles (done live 2026-12-22): HA NFS stays off `core-components`. `main_data_storage` is the internal 1.8 TiB mirror and still holds HA NFS plus `k8s-csi`. `usb_snapshots` is the USB 3.6 TiB pool with ISO/CT/OCI children and shares 9-11. Does not replace tier 1                                                                                                                                          | lab, ops  | done (destroy/recreate after NAS-write yes)                       |
| 3c  | USB landing zone: `stacks/truenas/infra` adopts USB ISO/CT/OCI datasets, snapshot replica datasets, local snapshot replication, USB shares 9-11, the ISO split cron, and periodic snapshot tasks. Logs stay on `main_data_storage`. PVE media and ISO mount USB. This change retires the old main CT and OCI datasets and shares 6-7 on apply; share 8 keeps exporting logs from main. Apply only after a reviewed plan | lab, ops  | Terraformer plan/apply after human review                         |
| 3d  | Dedicated `main_data_storage/pve` dataset (64K) and NFS host ACLs are declared in `stacks/truenas/infra`. Live guest disks are on PVE storage `truenas-nfs-pve`. Retire the root export once `k8s-csi` no longer depends on it                                                                                                                                                                                          | lab, ops  | Terraformer plan/apply after human review; disk moves in a window |
| 4   | Verify backups: fresh CT-PG backup, WAL archive plan, restore drill                                                                                                                                                                                                                                                                                                                                                     | hub, ops  | human sign-off                                                    |
| 5   | Capture a 7-day baseline (latency, error rate, resource use) for later comparison                                                                                                                                                                                                                                                                                                                                       | ops       | none                                                              |
| 6   | Inventory every K8s Secret the apps use; copy each to SSM or GitHub before P5                                                                                                                                                                                                                                                                                                                                           | hub, apps | checklist signed                                                  |
| 7   | Node-2 rejoin (done): apt, WoL MAC, HA affinity, facts PR #154. Node-2 is in `ha_nodes`                                                                                                                                                                                                                                                                                                                                 | ops       | done                                                              |

Rollback: revert the PR. No live resources change in this phase.

### H1: Module hardening (done in PR #148, needs live proof)

| #   | Task                                                                                       | Gate                     |
| --- | ------------------------------------------------------------------------------------------ | ------------------------ |
| 1   | `lxc-guest` and `qemu-guest` inputs (`keyctl`, `max_relocate`, `startup`, keys, HA values) | done, offline tests pass |
| 2   | Live plans for every existing stack show zero changes                                      | Terraformer              |
| 3   | New `pve-firewall` module (security groups, IP sets), as `manage=false` stubs first        | PR, plan                 |
| 4   | New `pve-access` module: pools, groups, roles, ACLs, one scoped token per environment      | PR, plan                 |
| 5   | New `compose-guest` profile over the guest modules, pinned golden template                 | PR, plan                 |

### Spike (before any app guest)

Run the plan in `compose-gitops-agent-spike.md`:

1. Plan the throwaway guest from `stacks/spike-compose-agents` through Terraformer (sandbox number,
   `manage=true`). Show the plan, get approval, apply.
2. Build the golden template, prove Docker-in-LXC (`nesting=1,keyctl=1`), secret fetch before
   Docker, and a reconcile dry run.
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

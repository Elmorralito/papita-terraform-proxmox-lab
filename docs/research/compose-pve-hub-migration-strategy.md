# Hub strategy: Kubernetes to Compose-on-Proxmox guests

> **Status: in progress** (drafted 2026-12-18; live read 2026-12-26 20:59 UTC). H0 facts and
> node-2 HA membership are applied (PR #154). Cluster is 5/5 after pve-005. NAS `pve` share and
> host ACLs are live. H1 module inputs landed in PR #148; `pve-firewall`, `pve-access` and
> `compose-guest` stubs exist with `manage=false`. 2026-12-24 and 2026-12-26 `plan-live` on `main`
> showed no guest changes (post-recovery: Actions run 52011190829). Config Cloud Backup already wrote S3.
> H2–H6 have not started. It is the
> "separate hub plan" that section 9 and the `hub-handoff` item of the cross-repo plan
> (`docs/architecture/compose-pve-delivery-plan.md` in papita-project-framework, PR #5) call for.
> Placeholders follow that plan: `node-1`..`node-4`, `CT-PG`, `CT-MON`, `CT-RUNNER`, `CT-SYNC`,
> `CT-HATCHET`, `CT-EDGE-A/B`, `CT-SMM`, `PIGGIES_PROD`. Real IPs, VMIDs and
> hostnames stay in `modules/cluster-facts` and the live state, not in this file.
>
> **Out of scope (2026-12-21):** Piggies preprod. Do not create `CT-PREPROD` or a preprod Compose
> guest. Ignore the existing K8s preprod environment until P5 retires the cluster.

## 1. Verdict

**Yes, this repository is affected, and it carries more of the migration than the framework plan
says.** The framework plan states "the hub repo only consumes the contract" and "nothing here
applies infrastructure" (section 9). In practice every phase except P0 (framework release) and
P2/P4 app-repo edits lands here (P3 preprod is skipped):

| Phase | Hub work in this repo                                                                    |
| ----- | ---------------------------------------------------------------------------------------- |
| P-1   | `cluster-facts` membership and HA facts; CT-RUNNER and CT-PG placement; backup stacks    |
| P1    | firewall groups, Compose guest profile, new stacks, registry, edge-gw, CT-HATCHET, IAM   |
| P2-P4 | one registry PR per app/env (data only), Caddy route flips, relay upstream flips         |
| P5    | destroy `k8s-ha`, `argocd-sync-runner`, Helm connectors, ESO IAM, Argo/Tailscale cleanup |

"PVE groups" is read here as "PVE guests (LXC/VM) instead of Kubernetes workloads". PVE 9 HA
groups no longer exist (they became HA rules), and `modules/lxc-guest` already says so.

## 2. Impact analysis (current code against the plan)

### 2.1 What must change

| #   | Area                                                     | Today                                                                                                                                                                                                                                                                    | Plan needs                                                                                                                                                    | Gap                                                                                                                                                                                                  |
| --- | -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| 1   | `modules/cluster-facts`                                  | 3 nodes (`node-1`, `node-3`, `node-4`); comment says the 2nd node left the cluster; `k8s` output with CP/worker specs; `unmanaged_guests` lists one CT                                                                                                                   | 4 nodes (node-2 rejoined 2026-12-16 and stays); a `compose_guests` fact set; G0 core pair                                                                     | Membership is stale against the plan. Needs live confirmation before any edit (see D1)                                                                                                               |
| 2   | `modules/lxc-guest`                                      | `nesting` only; HA assumes shared storage with a node-affinity rule; `max_restart=10`, no `max_relocate`; `start_on_boot=true`, no startup order; `firewall` is only the NIC flag; no SSH keys, no bootstrap                                                             | Docker-in-LXC (`nesting=1,keyctl=1`), `local-lvm` rootfs, restart-in-place HA, startup order and power class, firewall groups, Docker and reconcile bootstrap | New inputs (added, see H1): `keyctl`, `max_relocate`, `max_restart`, `startup`, `ssh_public_keys`; power class stays a tag. Bootstrap is the golden template (D3b)                                   |
| 3   | `modules/qemu-guest`                                     | HA hardcodes `max_relocate=3`, `max_restart=3`; clone of template 9000                                                                                                                                                                                                   | `PIGGIES_PROD` as a QEMU VM on `local-lvm` (C5), single guest with optional second later (C2)                                                                 | Make `max_relocate` and `max_restart` inputs (added, see H1); `max_relocate=0` for node-local disks, or the HA manager will loop on aborted migrations (the same failure already seen on the K8s CP) |
| 4   | PVE firewall                                             | None. `firewall=true` is a flag; the module comment says rules live on pfSense                                                                                                                                                                                           | Security groups `edge`, `app`, `stateful`, `runner`, `monitor` with negative tests                                                                            | New module `modules/pve-firewall` (security groups, IP sets, per-guest rules). Cluster-level options stay owned by `papita-proxmox-lab` step 14 (see R3)                                             |
| 5   | Stacks                                                   | `misc-core`, `k8s-ha`, `k8s-monitor`, `argocd-sync-runner`, plus AWS stacks                                                                                                                                                                                              | `compose-guests`, `edge-gw`, `hatchet`                                                                                                                        | Each new stack needs a `terraformer.yaml` project, a `stacks.registry.yaml` entry, a `clients.registry.yaml` entry, a state key and a `.papita/iac.yaml`                                             |
| 6   | Registries                                               | `helm.clients.registry.yaml` (Argo/Helm push model) and `clients.registry.yaml` (IaC)                                                                                                                                                                                    | `compose.clients.registry.yaml` plus `compose.schema.json`                                                                                                    | New registry, generated from `papita hub-snippets --target compose-pve`; consumed with `yamldecode(file())` so onboarding is data only                                                               |
| 7   | `stacks/aws-edge` relay                                  | Code now defaults `relay_backend_hosts` to `k8s-public-gw` then Compose `edge-a`/`edge-b`. Live relay stays on the previous single upstream until a deliberate replace. Instance still has `ignore_changes = [ami, user_data]` and `user_data_replace_on_change = false` | Two upstreams with health checks (C6), flipped per phase                                                                                                      | See R1: a normal apply will not change a running relay                                                                                                                                               |
| 8   | Tailscale ACL (`stacks/aws-edge/policy/*.hujson`)        | Grants `tag:aws-edge` to `tag:k8s-public-gw:443`; k8s tags                                                                                                                                                                                                               | Same tag name kept on edge-gw at cutover (C6); tailnet exposure for save-ma-money                                                                             | Add edge-gw nodes to the existing tag; rename only after P5                                                                                                                                          |
| 9   | `stacks/aws-bootstrap`                                   | `eso` IAM user and policy, permission boundary allows `ssm:GetParameter*`                                                                                                                                                                                                | `papita-ssm-sync` credentials per guest; DNS-01 credentials for Caddy; S3 for TrueNAS Cloud Backup and Postgres WAL                                           | New principals with least-privilege path scoping; retire `eso` at P5                                                                                                                                 |
| 10  | `modules/misc-core` (CT-PG)                              | Postgres 18 OCI CT on shared storage, daily vzdump to the logs NFS export                                                                                                                                                                                                | Per-app role and database, WAL archive to S3, streaming replica on `local-lvm`                                                                                | Verify where DB/role creation lives today (see D5); add archive and replica without recreating CT-PG                                                                                                 |
| 11  | Monitoring (`stacks/k8s-monitor`, `modules/k8s-monitor`) | Prometheus scrape jobs for K8s, Argo CD, kube-state-metrics                                                                                                                                                                                                              | Scrape edge-gw, CT-HATCHET, app guests, `papita-lab-health`; drop K8s targets at P5                                                                           | The module is named for K8s; rename is cosmetic and risky (`moved.tf`), so defer to post-P5                                                                                                          |
| 12  | CI                                                       | `reusable-helm.yml`, `client-helm-caller.workflow.yml`, `helm.schema.json`, Argo sync runner label, `ARGOCD_*` secrets                                                                                                                                                   | Keep until P5, then remove                                                                                                                                    | `.github/workflows/` edits need explicit approval                                                                                                                                                    |
| 13  | Docs                                                     | `docs/MIGRATION-STATE.md` tracks epic #127 (Argo CD, ESO, topology) as the active direction                                                                                                                                                                              | The new direction supersedes Phases 1-3 of that epic                                                                                                          | Update or mark superseded (see D2)                                                                                                                                                                   |

### 2.2 What stays as it is

- `envs/lab` (hub state and `spoke_contract` v1): additive changes only; consumers keep working.
- `stacks/misc-core`, `stacks/app-object-storage`, `stacks/aws-edge` (except the relay), Terraformer
  workflows, S3 state layout, the `papita-lab` runner path.
- `modules/k8s-*` and `stacks/k8s-ha`: untouched until P5. They are the warm rollback.

## 3. Risks and conflicts found

- **R1. The relay will not pick up a new upstream list.** `relay_backend_hosts` is rendered into
  `user_data`, and the instance ignores `user_data` changes. SSM is denied on the free plan, so there
  is no in-place update channel. Options for C6:
  - **(a, recommended, code landed)** `relay_backend_hosts` renders a health-checked upstream block.
    Default keeps `k8s-public-gw` primary and adds Compose `edge-a`/`edge-b` as backups. Roll it
    with a deliberate `-replace=aws_instance.relay[0]` in a low-traffic window. The EIP, security
    groups and IAM role are kept; the node re-registers on the tailnet (needs a fresh auth key at
    apply time, then clear it). Expect a short origin gap. HAProxy pins backends to Tailscale
    IPv4 addresses after join, and keeps unresolved names with `init-addr none`. Do not flip the
    primary until CloudFront smoke, latency, and login pass.
  - (b) Run a second relay instance and weight at DNS or CloudFront origin group level. No gap, but
    more cost and a larger Terraform change.
  - (c) Break-glass SSH edit on the box. Fast, but drifts from code. Not recommended.
- **R2. K8s guests are on node-local disks and HA keeps fighting them.** The new guests also use
  `local-lvm`, so `max_relocate` must be 0 for them from day one, or HA repeats the aborted-migration
  loop recorded for the K8s CP. This is the main reason `lxc-guest` and `qemu-guest` need `max_relocate` as an input.
- **R3. Firewall lockout.** Managing cluster-level firewall options from Terraform can cut off the
  nodes, the QDevice or the Tailscale path. Terraform owns security groups, IP sets and per-guest
  rules only. Enabling the cluster firewall and its default policy stay in `papita-proxmox-lab`
  (step 14). Every firewall apply is preceded by a console-reachable rollback path.
- **R4. Terraformer blast radius.** `parallel_apply: false` helps, but a single state holding prod
  and prod guests lets one plan touch both. Mitigation (D6): one stack, one state key and
  one Terraformer project per in-scope environment, each filtered to its own registry entries.
- **R5. Membership versus placement (resolved in code 2026-12-18).** Facts were 3-node while the
  plan depends on a 4-node G0 (core pair plus QDevice). Adding the node naively would have moved
  `k8s-worker-01/02` and rewritten HA rules on three live containers, because stacks derived both
  from the full node list. Membership (`nodes`), HA affinity (`ha_member_nodes`), and guest
  placement (`placement_nodes`) are now separate.
- **R6. Two secret systems at once.** ESO (K8s) and `papita-ssm-sync` (guests) read the same
  `/papita/lab/*` paths during the overlap. That is fine for reads, but IAM must not be widened for
  the new principal beyond `/papita/lab/<app>/<env>/*`.
- **R7. Direction reversal.** Epic #127 invested in Argo CD, ESO and a 1xCP topology. Finishing
  Phase 3 of that epic (revoking the push SA and kubeconfig) is still correct hygiene, but new
  investment in Argo/ESO should stop.
- **R8. CT-RUNNER and CT-SYNC.** Compose delivery runs through CT-RUNNER over SSH. The plan moves
  its rootfs to `local-lvm` (NAS gate). `argocd-sync-runner` (CT-SYNC) is retired at P5 only.
- **R9. Capacity.** About 22 GiB is free for the parallel run (plan P1). The new guests plus
  CT-HATCHET and edge pair must fit while K8s still runs. Verify with a read-only capacity check
  before each new guest.

## 4. Target repository shape

```
modules/
  cluster-facts/       + compose_guests facts, 4-node membership (after D1); k8s output kept until P5
  lxc-guest/           + keyctl, max_relocate, max_restart, startup, ssh keys (done)
  qemu-guest/          + max_relocate, max_restart inputs (done)
  pve-firewall/        NEW security groups, ip sets, per-guest rule attachment
  compose-guest/       NEW thin profile over lxc-guest/qemu-guest: pinned golden template
                       (Docker, reconcile, ssm-sync baked in, section 7a), firewall group, tags,
                       ForceCommand key; no provisioners
stacks/
  compose-guests/      NEW one stack for all app guests (CT-SMM as LXC, PIGGIES_PROD
                       as QEMU), parameterised by `env`; one state key and one Terraformer project
                       per env (compose-guests-prod, plus CT-SMM) (D6, R4). No preprod project.
  edge-gw/             NEW CT-EDGE-A/B (Caddy, Tailscale, Keepalived VIP), Caddy routes from registry
  hatchet/             NEW CT-HATCHET (digest-pinned Hatchet Lite, Caddy TLS)
connectors/
  compose.clients.registry.yaml   NEW one entry per app/env (guest, exposure, ingress, secrets, power)
  compose.schema.json             NEW validated in CI (VMID, IP, host collisions)
```

Registry-driven rule: adding an app or environment is a registry PR only. If an app needs code in
this repo, the contract is missing a field (same principle as the framework plan, section 10).

## 5. Phased strategy

Each phase starts read-only (MCP inventory, `terraform plan`), shows the plan, waits for an
explicit approval, applies exactly that plan through Terraformer, then verifies. No phase is applied
without the previous exit gate.

### Phase H0: reconcile facts (applied; PR #154)

Status: live 2026-12-26 20:59 UTC. Five nodes online, quorate, QDevice connected, HA freeze,
one vote per node. Core guests and the three K8s VMs are running after the reboot recovery.
Live `plan-live` on 2026-12-24 and post-recovery 2026-12-26 (Actions run 52011190829) showed no guest
changes. Config Cloud Backup already wrote `truenas-config/` (newest object 2026-12-24 00:04:50 UTC).
Disks ONLINE. Scratch dataset `config-restore-drill` was absent from the 2026-12-26 inventory.
SMTP ([issue 168](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/168)) is deferred
until post-migration follow-ups. Hub-lab stays plan-only; spokes read `last_verified` from git
cluster-facts (2026-12-26).
7-day baseline close is deferred to a later phase.

1. Confirm live membership, vote count, HA state and free RAM per node through the Proxmox MCP
   (read tools only).
2. Decide D1 (node-2 in or out), then PR: `cluster-facts` nodes, HA nodes, NFS client hosts,
   `last_verified`; keep `contract_version` at 1 if the change is additive.
3. Verify: `plan` of `hub-lab`, `misc-core`, `k8s-ha`, `k8s-monitor` shows **no guest changes**
   (facts only). Any diff on a guest stops the PR.

- Rollback: revert the PR.

### Phase H1: module hardening (no live resources)

1. **Done locally 2026-12-18.** `lxc-guest`: added `keyctl`, `ssh_public_keys`, `startup`,
   `max_restart`, `max_relocate`. Defaults leave the container config unchanged (no `startup` or
   `user_account` block, `keyctl` unset, `max_restart=10`, `max_relocate` unset). No separate
   `ha_mode` input: restart-in-place is `ha_enabled=true`, `ha_nodes=[<its node>]`,
   `max_relocate=0`, which keeps the module surface small.
2. **Done locally 2026-12-18.** `qemu-guest`: `max_restart` and `max_relocate` inputs, defaults
   3 and 3 (the old hardcoded values).
   Evidence: `terraform test` with a mocked provider, 3 runs in `lxc-guest` and 2 in `qemu-guest`
   (defaults unchanged, new inputs applied, negative `max_relocate` rejected), all passing;
   `validate` passes on both modules, on `k8s-monitor` and `misc-core` modules and on the four stacks
   that call them; READMEs regenerated with `terraform-docs`. 2026-12-24 and 2026-12-26 `plan-live` on
   `main` showed no guest diff for `misc-core`, `k8s-ha` and `k8s-monitor`. PR plans skip S3 state.
   Design item closed 2026-12-26: **reject** `ignore_changes = [operating_system]` on `lxc-guest`.
   `main` tracks `operating_system` (template + OS type). An `ostemplate` pin change must show in
   the Terraform plan; `ignore_changes` would hide that replacement. Accidental recreate is stopped
   by reviewing the plan, not by ignoring the block. `lxc-guest` stays without that lifecycle rule.
   `misc-core` keeps its own `operating_system` ignore for CT-PG import safety; that is a different
   module and is unchanged.
3. New `pve-firewall`, `pve-access` and `compose-guest` modules; `manage=false` stubs first.
   Local 2026-12-24: stub tests pass. `compose-guest` takes a pinned `guest_template`.
   `ignore_changes` on `operating_system` is rejected; plans on `main` keep tracking the block.
   3b. **Template spike (one throwaway guest, sandbox VMID band):** build the golden template, create a
   guest from it, prove Docker-in-LXC (`nesting,keyctl`), ssm-sync ordering before Docker, and a
   reconcile dry run; destroy the guest. The real image is built only after this passes.
   2026-12-26: stock Debian guest proved Docker-in-LXC, a reconcile dry run, and ssm-sync before
   Docker, then was destroyed. A second guest from golden template `0.1.0` proved Docker-in-LXC
   with root `keyctl`, a live C0 retest, T17 and T18, then was destroyed. Terraform creates
   Compose guests with nesting only; keyctl stays a root action and is ignored in later plans.
   T16 first failed on compact `daemon.json`; a retest on template `0.1.1` reported
   `changed=0`. T15 restart-in-place HA passed on a later throwaway guest; that guest
   was destroyed.
   App-delivery matrix results are in `compose-gitops-agent-spike.md`.
4. Verify: `terraform validate`, `plan` on every existing stack shows **zero changes**; fixture plans
   for the new modules; `.github/scripts/tf_policy_gate.sh`; docs regenerated.

- Rollback: revert the PR (no live resources yet).

### Phase H2: registry and CI

1. Add `compose.clients.registry.yaml` and `compose.schema.json` with a collision check (VMID, IP,
   hostname). Mirror the VMID registry idea already listed in `ROADMAP-INTEGRATOR.md` (3.1).
2. Wire new stacks into `terraformer.yaml`, `stacks.registry.yaml`, `clients.registry.yaml`
   (`manage=false`).
3. Approval needed for any `.github/workflows/` change; prefer extending `resolve_stacks.py`
   inputs over new workflows.

- Verify: CI green; Terraformer autoplan shows the new projects as no-ops.

### Phase H3: IAM and secrets plumbing (`aws-bootstrap`)

1. New least-privilege principals: `ssm-sync` (path-scoped read per guest or per app/env), DNS-01
   (only `_acme-challenge` records in the lab zone), backup writer (S3 prefix for WAL/Cloud Backup,
   selected Region only).
2. Keys are seeded out-of-band into the guests (no secrets in state outputs or Git).
3. Verify: `plan` shows additions only; permission boundary still satisfied; negative test: the new
   principal cannot read another app's path.

- Rollback: destroy only the new principals.

### Phase H4: P1 foundation (guests and edge, strangler order)

1. **Firewall groups first**, attached to nothing, then to the first guest (R3).
2. **edge-gw (P1b):** build CT-EDGE-A/B with routes pointing at the existing K8s ingress. Add the
   relay dual-upstream change (R1) in its own PR and its own window. Flip the relay upstream to
   edge-gw only after smoke through CloudFront, latency within baseline plus 10%, and login pass.
   Rollback: relay upstream back to the K8s gateway (still running).
3. **hatchet (P1c):** CT-HATCHET against the same `hatchet` database and keysets, Caddy TLS in
   front. Tokens are re-issued per tenant. Hub-side NetworkPolicy egress for K8s workers goes through
   the Helm path while Helm still exists.
4. **compose-guests (per env):** apply save-ma-money, then prod, as separate Terraformer projects
   and state keys. Empty guests with Docker, reconcile and ssm-sync, restart in place (`max_relocate=0`, `ha_nodes=[its node]`),
   firewall negative tests. Do not apply a preprod guest.

- Gate per step: shown plan, approval, Terraformer apply, verify.

### Phase H5: per-app cutovers (data only)

For each of P2 (save-ma-money) and P4 (Piggies prod), the hub change is one
registry entry plus one Caddy route flip:

1. Registry PR adds the app/env (guest, ingress, secrets, power class).
2. Route flip PR changes the edge-gw upstream from K8s to the guest.
3. K8s workers scaled to 0 in the same window where two writers would conflict (Gmail polling,
   Hatchet workers). That scale-down happens in the app/Helm path, not here.

- Rollback: revert the route PR; K8s stays warm until P5.

### Phase H6: P5 retirement (each step its own plan and approval)

Order, after the 7-14 day soak with K8s VMs off:

1. Remove Helm connectors: `helm.clients.registry.yaml`, `helm.schema.json`,
   `client-helm-caller.workflow.yml`, `reusable-helm.yml` (workflow edit needs approval).
2. `terraform destroy` for `stacks/k8s-ha` (separate plan, shown and approved). Remove
   `modules/k8s-*`, the `k8s` output in `cluster-facts` and its `moved.tf` files afterward, with a
   `contract_version` bump and changelog note.
3. `terraform destroy` for `stacks/argocd-sync-runner` (CT-SYNC).
4. Remove the `eso` IAM user and policy from `aws-bootstrap`.
5. Tailscale: clean `tag:k8s*` entries; rename `tag:k8s-public-gw` last (needs relay and ACL in step).
6. Drop K8s scrape jobs and `argocd` rules from `stacks/k8s-monitor/addons`.
7. Snapshot then remove the K8s datasets via TrueNAS (outside this repo).

- Never batch destroys; verify each with a fresh plan first.

## 6. PR breakdown

| #     | PR                                                                 | Phase | Risk                 | Approval needed                |
| ----- | ------------------------------------------------------------------ | ----- | -------------------- | ------------------------------ |
| 1     | This document, `MIGRATION-STATE.md` note                           | -     | docs                 | commit                         |
| 2     | `cluster-facts` reconcile                                          | H0    | low (facts)          | commit, push                   |
| 3     | `lxc-guest` / `qemu-guest` inputs, zero-diff                       | H1    | medium               | commit; plan evidence          |
| 4     | `pve-firewall`, `compose-guest` modules (stubs)                    | H1    | low                  | commit                         |
| 5     | Registry, schema, CI wiring, `terraformer.yaml`                    | H2    | medium               | commit; workflows approval     |
| 6     | IAM principals in `aws-bootstrap`                                  | H3    | high (IAM)           | commit; apply approval         |
| 7     | `edge-gw` stack                                                    | H4    | medium               | apply approval                 |
| 8     | Relay dual upstream                                                | H4    | high (public path)   | apply approval; window         |
| 9     | `hatchet` stack                                                    | H4    | high (shared engine) | apply approval; window         |
| 10    | `compose-guests` stack, applied per env (save-ma-money, then prod) | H4    | medium               | apply approval each            |
| 11    | Registry entries + route flips (3 per app)                         | H5    | medium               | apply approval each            |
| 12-17 | Retirement steps                                                   | H6    | destructive          | separate destroy approval each |

Branch and title format follow the repo convention, for example
`ops/<PREFIX>-NNN: [infra] ...`, with one `EPIC` label for the program (this repo's issue
templates and `.github/PULL_REQUEST_TEMPLATE.md` apply).

## 7. Decisions

Decided 2026-12-18 unless marked open.

- **D1. Node-2: decided, in the cluster (4 nodes).** `cluster-facts` lists it as a member
  and as a full HA member (`ha_member_nodes` = all cluster nodes, sorted). Guest placement
  stays on `pve-001`/`pve-003`/`pve-004` so workers do not re-slot. Apply stays gated.
- **D2. Epic #127: decided, superseded.** Phases 1-3 are superseded by this plan. Keep only the
  Phase 3 hygiene (revoke the push SA and kubeconfig). No new Argo CD or ESO work.
- **D3. Secret and key source: decided, "K8s vault or GitHub".** Deploy SSH keys live in GitHub
  Environment secrets; anything currently only in K8s secrets must be moved to SSM
  (`/papita/lab/<app>/<env>/*`) or GitHub **before** P5, because the K8s secrets disappear with
  the cluster. Add an inventory step in H3: list every K8s Secret the apps consume, confirm each
  has an SSM or GitHub copy, then mark the K8s copy as removable.
  **D3b. Guest bootstrap: decided, golden rootfs template (`vztmpl`) on shared storage.** See
  section 7a. Rejected: a Terraform provisioner (apply depends on a fresh guest being reachable and
  leaves half-configured guests on failure) and a hand-run script (not reproducible, and the plan's
  "replacement guest plus redeploy" recovery, scenario S6, needs reproducibility).
- **D4. Relay: decided, replace the instance in a window (R1 option a).** Rehearse on a sandbox
  first; fresh Tailscale auth key at apply time, then clear it.
- **D5. Shared database: decided, CT-PG is CT 230.** Role and database creation happens on that
  container, so it stays a human-approved shared-database change (not Terraform). The new
  `papita_transactions` role/database and the WAL-archive and replica changes follow the same path.
  Confirm whether the existing roles were created by hand or by `modules/misc-core` scripts before
  writing the runbook.
- **D6. Stack granularity: decided, one `compose-guests` stack, split by environment.** Same code
  and one directory; each in-scope environment has its own state key and its own Terraformer
  project, and reads only its own entries from `compose.clients.registry.yaml` (filter on `env`).
  Preprod is out of scope, so there is no preprod state key. Guest kind
  (LXC or QEMU) is a registry field, not a reason to split stacks.

## 7a. Guest bootstrap: golden template

**Shape.** One versioned Debian 13 LXC rootfs archive, `papita-compose-guest-<version>.tar.zst`,
stored on the shared `media` export (content `vztmpl`, visible from every node). The
`compose-guest` module passes it as `ostemplate`; nothing else about guest creation changes. It is
the same mechanism the repo already uses for other container templates, so there is no per-node
template CT to clone and keep in sync (app guests are on node-local `local-lvm`).

**Baked in (the same for every guest, no secrets):**

- Docker Engine and containerd pinned by version, `userland-proxy: false`, log rotation.
- The pinned `papita-compose-reconcile` script, the ForceCommand wrapper, `papita-ssm-sync`
  (systemd unit ordered before Docker, runs as root, writes `0400` files to `/run/papita-secrets`).
- Base hardening: unattended security upgrades, no password SSH, `nftables`-free (the PVE firewall
  enforces L3/L4), node-exporter for CT-MON, time sync.
- A `/etc/papita/guest.env` reader so one image serves every app (values come from outside).

**Injected per guest (outside the image):**

| Item                                 | How                                                                                                      | Where it lives                                  |
| ------------------------------------ | -------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| Hostname, IP, tags, power class      | Terraform (`lxc-guest` inputs from the registry)                                                         | state                                           |
| Deploy SSH public key (ForceCommand) | `ssh_public_keys` input                                                                                  | GitHub Environment secret holds the private key |
| `papita-ssm-sync` AWS credentials    | seeded once out of band into a `0400` file (same practice as the existing runner), never in state or Git | SSM-scoped IAM user from H3                     |
| App secrets                          | `papita-ssm-sync` at boot, from `/papita/lab/<app>/<env>/*`                                              | SSM                                             |
| App images and Compose files         | reconcile (push model)                                                                                   | `release/<env>` bundle                          |

**Build and release.**

1. A build script in `papita-proxmox-lab` (`deploy/` is approval-gated there) produces the
   archive from a Debian 13 base on CT-RUNNER, writes a SHA-256 file next to it, and a
   `MANIFEST` listing package and Docker versions.
2. The archive is uploaded to the media export. Names are immutable; a new build is a new version.
3. The registry pins `guest_template: papita-compose-guest-<version>` per guest. Terraform only
   consumes a pinned name, so a template change is an explicit registry PR with a plan.
4. Template pin changes stay visible on `main`. `ostemplate` changes force replacement in the
   provider, so `lxc-guest` does **not** set `lifecycle { ignore_changes = [operating_system] }`.
   A registry pin bump must appear as a replace in the plan; apply that replace only after review.
   In-place package upgrades stay with the reconcile (apt/Docker pin bump through the bundle).
   Deploying a **replacement guest** from the new template remains the DR path.
5. QEMU (`PIGGIES_PROD`): the same recipe, built into a qcow2 cloud image and registered as a
   template VM (the repo already clones template 9000 through cloud-init). The prod VM follows
   the same pinning rule: template changes stay tracked in the plan.

**Why it fits this architecture.**

- Guests are disposable and recoverable by replacement; the image makes replacement identical.
- Nothing secret is in the image or in Terraform state; the ssm-sync bootstrap credential is the
  only manual seed, and its blast radius is one app/env path.
- Apply never needs to reach into a new guest, so Terraformer plans/applies stay pure PVE API calls.
- A bad template is caught on the spike guest or `CT-SMM` first (app guests pin versions independently).

**Risks.**

- Template drift between app guests: CI check that pins differ by at most one version
  at cutover time, and the pin is printed in the plan summary.
- A compromised template reaches every guest: checksum verified at build and at first boot;
  build runs on CT-RUNNER only, with the build log kept.
- Nested Docker in unprivileged LXC needs `nesting=1,keyctl=1` and AppArmor profile checks; verify
  on one throwaway guest (H1 exit test) before building the real image.

## 8. Verification checklist (per phase)

- `terraform fmt -check`, `validate`, and `plan` for every stack touched; zero guest diffs in H0/H1.
- Terraformer `plan` output shown and approved before each `terraformer apply`.
- `papita doctor secrets` and `papita doctor project` green; gitleaks green.
- Firewall negative tests (forbidden source cannot reach app ports; RFC1918 egress blocked except
  the allowed services) before any route flip.
- Read-only MCP checks before and after each apply: `pve_cluster_health` 5/5,
  `pve_get_ha_status` without `error`, `freeze` or `migrate`.
- Smoke through CloudFront and LAN after each edge or relay change; compare with the 7-day
  baseline from P-1 step 5.

## 9. Not covered here (other repos)

TrueNAS tier 0/1/2 hardening, QDevice and power controller (`papita-proxmox-lab`), the framework
contract, CLI, reusable workflows and Copier template (`papita-project-framework`), and the app
repo changes in `Piggies-VetPharma-Track` and `save-ma-money`. This plan only defines what this
repo must provide and in which order.

# Spike: app delivery, drift correction and self-heal on PVE guests

> **Status: live spike complete.** The first throwaway guest was stock Debian 13
> (2026-12-26). A second throwaway guest from golden template `0.1.0` ran the same day:
> Docker-in-LXC, C0 retest, T16–T18, then destroy. T16 was retested on template `0.1.1`
> and passed. T15 HA restart-in-place passed on a later throwaway guest the same day.
> Companion to `compose-pve-hub-migration-strategy.md` (phase H1, template spike 3b).
> Placeholders follow that document; real IPs, VMIDs and hostnames stay in
> `modules/cluster-facts` and live state. Approval of the candidate list does not cover
> commit, plan or apply; each needs its own yes.

## 1. Scope and ownership

| Concern                                                                            | Owner                                                             | Notes                                                  |
| ---------------------------------------------------------------------------------- | ----------------------------------------------------------------- | ------------------------------------------------------ |
| PVE guests (LXC, QEMU), ISOs and templates, pools, ACLs, firewall groups, HA rules | Terraform/OpenTofu (`bpg/proxmox`) via Terraformer                | Infra layer                                            |
| System components the apps need (CT-PG, CT-HATCHET, edge-gw, monitoring)           | Terraform/OpenTofu                                                | Shared services are infra, not app deploys             |
| AWS cloud-edge (CloudFront, relay, Cognito, DNS, IAM, S3, SSM)                     | Terraform/OpenTofu (`stacks/aws-*`)                               | Unchanged                                              |
| Guest OS baseline (packages, Docker pin, users, sysctl, node-exporter)             | Ansible                                                           | Tag-based dynamic inventory, `pct` over SSH            |
| App delivery for Piggies and save-ma-money (Compose bundles)                       | doco-cd **or** the planned push reconcile (decided by this spike) | Digest-pinned images, `release/<env>` as desired state |
| Status and health visibility                                                       | Existing CT-MON (Prometheus, alerts, Uptime Kuma)                 | No fleet UI needed                                     |

Out of scope: Komodo (UI and fleet features not needed; revisit only if that changes), Portainer,
Dockge, native OCI application containers (tech preview, no Compose, no healthchecks), PVE
reconcilers proxmops, ProxOps and proxxx (re-evaluate at 1.0), Proxmox Datacenter Manager.

## 2. Candidates for the app layer

| ID  | Candidate                        | Model                                                                            |
| --- | -------------------------------- | -------------------------------------------------------------------------------- |
| C0  | Planned push reconcile (control) | CI to SSH ForceCommand, migrate, `up --wait`, smoke, rollback                    |
| C1  | doco-cd                          | Agent per guest, poll or webhook, read-only repo token, SOPS or external secrets |

Ansible is not a CD candidate; it owns the baseline and fleet operations only.

## 3. Drift and self-heal policy (decided)

Detect everywhere. Auto-correct only low-risk, stateless, reversible items. Everything else is
detect, alert, human-approved apply.

| Layer                                                         | Detect                                                                           | Correct                                                                        | Mode                                                              |
| ------------------------------------------------------------- | -------------------------------------------------------------------------------- | ------------------------------------------------------------------------------ | ----------------------------------------------------------------- |
| Terraform-managed guests and edge                             | Scheduled `plan -detailed-exitcode` (0 clean, 2 drift, 1 error), read-only token | Terraformer apply after approval                                               | **Approve** (Terraformer drift remediation is alpha; keep it off) |
| Guest OS baseline                                             | Ansible `--check --diff`, JSON callback, alert if `changed>0`                    | Ansible apply in a window, one group at a time                                 | **Approve**                                                       |
| Stateless app services (frontend, backend, stateless workers) | doco-cd sync or the scheduled drift job (`deployed.json` vs `release/<env>`)     | Redeploy the pinned revision                                                   | **Auto**                                                          |
| Stateful and shared services (Postgres, Redis, Hatchet)       | Same detection                                                                   | Redeploy only by approved action                                               | **Approve**, never auto-restart on health                         |
| Process crash                                                 | Restart policy (`unless-stopped`, `on-failure:N` for workers)                    | Docker restarts                                                                | **Auto**                                                          |
| Unhealthy but running                                         | Healthcheck status                                                               | Capped host-side watcher (no Docker socket exposed to a container), then alert | **Auto once, then alert**                                         |
| Node failure                                                  | PVE HA                                                                           | HA restart (restart-in-place, `max_relocate=0` for node-local disks)           | **Auto**                                                          |

Rules: every auto-correct has a retry cap and backoff, emits an alert, and records the revision it
restored. Migrations never roll back; schema changes stay outside the auto path.

## 4. Environment (needs approval before creation)

- One throwaway guest in the sandbox VMID band from the golden template (`nesting=1,keyctl=1`),
  `local-lvm`, `ha_mode=none`, firewall group `app`, tag `spike`. T15 used a later throwaway
  guest with restart-in-place HA on a non-entry member.
- A throwaway Git repo with a dummy app (stateless web plus worker, a stateful Redis, a migrate
  job, healthchecks) and digest-pinned images. No real data or production secrets.
- Destroy the guest at the end. The Terraform plan for it is shown and approved separately.

## 5. Test matrix

| #   | Scenario                                               | C0    | C1    | Pass criteria                                                                                                                                                                                                                                                                |
| --- | ------------------------------------------------------ | ----- | ----- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| T1  | Deploy a new revision                                  | pass  | pass  | C0: digest pins matched. C1: doco-cd deployed the local Git dummy app on the same pins.                                                                                                                                                                                      |
| T2  | Migrate fails                                          | pass* | n/a   | C0: migrate exit 1 kept `deployed.json` on the previous revision. *Failed release dirs stay on disk. C1 dummy app had no migrate job.                                                                                                                                        |
| T3  | `up --wait` times out                                  | fail  | fail  | C0 rolled `deployed.json` back, but the failed Compose project stayed running. C1 marked deploy failed and left the unhealthy revision in place.                                                                                                                             |
| T4  | Rollback to an older tag                               | fail  | pass* | C0 rollback picks the second-newest release dir by mtime, not `current`. C1 Git revert restored health in one poll. *Privileged flag from an earlier commit remained.                                                                                                        |
| T5  | Manual drift on a stateless service                    | fail  | pass  | C0 has no drift job; a stopped worker stayed down. C1 restarted the worker on the next poll.                                                                                                                                                                                 |
| T6  | Manual drift on Redis                                  | fail  | fail  | C0 did not detect or alert. C1 auto-restarted Redis, which the policy forbids for stateful services.                                                                                                                                                                         |
| T7  | Stack removed from Git                                 | fail  | pass* | C0 prune dropped the oldest release dir and left that Compose project running. C1 removed the deleted service. *The prune test also dropped Redis because of a bad edit.                                                                                                     |
| T8  | Agent restart mid-sync                                 | fail  |       | C0: killing reconcile mid-deploy left a new project running while `deployed.json` stayed on the old revision.                                                                                                                                                                |
| T9  | Two deploys race                                       | pass  |       | C0: second deploy failed closed on the flock. C1 race was inconclusive.                                                                                                                                                                                                      |
| T10 | Secrets at boot (ssm-sync before Docker)               | pass  | pass  | Throwaway SecureString under `/papita/lab/spike/lab/probe`. Guest key is path-scoped and `0400`. Boot journal: sync finished, then Docker started. Missing credentials: sync failed, Docker stayed down, no file in `/run/papita-secrets`. Key cannot read another app path. |
| T11 | Unpinned tag, `privileged`, socket mount, host network | pass  | fail  | C0 rejected unpinned, privileged, host network and `docker.sock`. C1 applied `privileged: true`.                                                                                                                                                                             |
| T12 | Process crash                                          | pass  | pass  | `kill -9` of the main process restarted under `unless-stopped`. `docker kill` is treated as a manual stop and does not restart.                                                                                                                                              |
| T13 | Unhealthy but running                                  | fail  | fail  | C0 has no host watcher. C1 restarted the unhealthy container repeatedly.                                                                                                                                                                                                     |
| T14 | Slow start (long `start_period`)                       | pass  |       | C0 `--wait` succeeded with `start_period: 25s`.                                                                                                                                                                                                                              |
| T15 | Node loss (HA drill, separate window)                  | pass  | n/a   | Restart-in-place on a non-entry HA member (`max_relocate=0`). Node shutdown froze the guest; no migrate. After wake, HA restarted it in place. Cluster stayed quorate.                                                                                                       |
| T16 | Ansible check on a clean guest                         | pass  | n/a   | First golden guest `--check` reported `changed=2` on compact `daemon.json`. After the recipe matched Ansible, a throwaway guest from `0.1.1` reported `changed=0`.                                                                                                           |
| T17 | Ansible check after a hand edit                        | pass  | n/a   | After a `max-size` 10m to 1m hand edit, `--check --diff` reported the drift.                                                                                                                                                                                                 |
| T18 | Terraform drift plan after a hand edit (CPU or memory) | pass* | n/a   | Live plan detected `cores` 1 to 2. The same plan also wanted `keyctl` true to false after the root enable; `lxc-guest` now ignores that flag.                                                                                                                                |
| T19 | Compromised credential                                 | pass  | fail  | C0 deploy key is ForceCommand-only (`deploy`/`status`/`rollback`). C1 mounts the Docker socket; a stolen agent is host-root on the guest.                                                                                                                                    |
| T20 | Idle resource use                                      | pass  | pass  | During the dummy stacks the guest used about 245 MiB of 2 GiB and ~3% of 2 vCPU.                                                                                                                                                                                             |

## 6. Security checks (must pass to adopt doco-cd)

- No Docker socket exposed beyond the guest; no inbound SSH from CI for the pull path.
- Read-only repository credential scoped to the deploy repository.
- Branch protection on the followed branch; document who can push there.
- Webhook endpoints signed and reachable only from the intended source.
- Agent version and image digest pinned; licence recorded.
- No secrets in agent logs (`papita doctor secrets` stays green).
- The compose policy (T11) is enforced in CI, because the agent will not enforce it.

## 7. Decision rules

- Adopt doco-cd only if T2, T3, T6, T9, T11 and T19 pass and the security checks hold.
- If doco-cd cannot roll back on a failed `up --wait`, keep C0 for the deploy step and use doco-cd
  only for drift detection.
- If neither passes, keep C0 and shorten the `reusable-compose-drift` interval.
- Ansible and the Terraform drift plan are adopted regardless of the app-layer result.

**2026-12-26 result:** keep **C0** (push reconcile). doco-cd failed T3, T6, T11 and T19, and it
auto-corrected Redis. The matrix above is the first live guest run.

**Golden-template pass (same day):** archive `papita-compose-guest-0.1.0.tar.zst` was built and
uploaded. A second throwaway guest booted from it with nesting, then root `keyctl`. Docker
26.1.5, Compose 2.26.1 and PyYAML 6.0.2 were present. C0 deploy of rev1 then rev2, rollback to
rev1, and `check` all passed on one Compose project. T17 and T18 detected the hand edits. T16
failed the clean-guest bar until the template `daemon.json` matches Ansible. The guest was
destroyed; the post-destroy plan was clean.

**T16 retest (same day):** a throwaway guest from `papita-compose-guest-0.1.1.tar.zst`
booted with nesting, then root `keyctl`. Ansible `--check --diff` reported `changed=0`.
The guest was destroyed; the post-destroy plan was clean.

**T15 HA (same day):** a throwaway guest on a non-entry HA member used restart-in-place
(`ha_enabled`, affinity to that node, `max_relocate=0`, `local-lvm`). The drill used the
stock Debian guest already on that node. An approved node shutdown left the cluster
quorate; HA froze the guest on that node and did not migrate it; other HA guests stayed
started. After Wake-on-LAN the node returned and HA restarted the guest in place. The
guest, HA resource and affinity rule were destroyed; the post-destroy plan was clean.

## 8. Rollback and cleanup

- First spike guest destroyed 2026-12-26 (`manage=false` apply; post-destroy plan clean).
- Golden-template guest destroyed the same day (`manage=false` apply; post-destroy plan clean).
- T16 retest guest from template `0.1.1` destroyed the same day (`manage=false` apply; post-destroy plan clean).
- T15 HA guest destroyed the same day (`manage=false` apply; HA resource and rule gone; post-destroy plan clean).
- Throwaway SSM probe and IAM user `papita-ssm-sync-spike` deleted the same day.
- Record results here and update the strategy document (caveat C1).

## 9. Approvals needed

1. Any `.github/workflows/` or `deploy/` change for scheduled drift jobs.

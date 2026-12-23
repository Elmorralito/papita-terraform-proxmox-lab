# Spike: app delivery, drift correction and self-heal on PVE guests

> **Status: draft, nothing applied or committed.** Rescoped 2026-12-18. Companion to
> `compose-pve-hub-migration-strategy.md` (phase H1, template spike 3b). Placeholders follow that
> document; real IPs, VMIDs and hostnames stay in `modules/cluster-facts` and live state.
> Approval of the candidate list does not cover commit, plan or apply; each needs its own yes.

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
  `local-lvm`, `ha_mode=none`, firewall group `app`, tag `spike`.
- A throwaway Git repo with a dummy app (stateless web plus worker, a stateful Redis, a migrate
  job, healthchecks) and digest-pinned images. No real data or production secrets.
- Destroy the guest at the end. The Terraform plan for it is shown and approved separately.

## 5. Test matrix

| #   | Scenario                                               | C0  | C1  | Pass criteria                                                                   |
| --- | ------------------------------------------------------ | --- | --- | ------------------------------------------------------------------------------- |
| T1  | Deploy a new revision                                  |     |     | Running digests equal the manifest                                              |
| T2  | Migrate fails                                          |     |     | Old release keeps running, alert                                                |
| T3  | `up --wait` times out                                  |     |     | Rollback to previous digests                                                    |
| T4  | Rollback to an older tag                               |     |     | Under 1 minute with cached images                                               |
| T5  | Manual drift on a stateless service                    |     |     | Detected and auto-corrected within the interval, alert sent                     |
| T6  | Manual drift on Redis                                  |     |     | Detected and alerted, **not** auto-corrected                                    |
| T7  | Stack removed from Git                                 |     |     | Prune policy honoured, nothing outside the repo touched                         |
| T8  | Agent restart mid-sync                                 |     |     | No double deploy, state recovered                                               |
| T9  | Two deploys race                                       |     |     | Serialised, no half-applied release                                             |
| T10 | Secrets at boot (ssm-sync before Docker)               |     |     | Only in `/run/papita-secrets`; none in Git, state or logs                       |
| T11 | Unpinned tag, `privileged`, socket mount, host network |     |     | Rejected by CI `compose-check`; C0 also re-checks on the guest                  |
| T12 | Process crash                                          |     |     | Restarted by policy, alert on repeat                                            |
| T13 | Unhealthy but running                                  |     |     | One capped restart, then alert, no loop                                         |
| T14 | Slow start (long `start_period`)                       |     |     | No false restart                                                                |
| T15 | Node loss (HA drill, separate window)                  |     |     | Guest restarts in place or on the allowed node; apps recover                    |
| T16 | Ansible check on a clean guest                         |     |     | Zero `changed` before any drift test                                            |
| T17 | Ansible check after a hand edit                        |     |     | `changed>0` reported, nothing modified                                          |
| T18 | Terraform drift plan after a hand edit (CPU or memory) |     |     | Exit code 2, alert, no apply                                                    |
| T19 | Compromised credential                                 |     |     | Blast radius documented per credential (repo token, webhook secret, deploy key) |
| T20 | Idle resource use                                      |     |     | RAM and CPU per guest recorded                                                  |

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

## 8. Rollback and cleanup

- Destroy the spike guest (separate plan, shown and approved).
- Delete the throwaway repo and tokens; rotate any credential pasted into a guest.
- Record results here and update the strategy document (caveat C1).

## 9. Approvals needed

1. Commit of this document (branch needs an issue ID).
2. Terraform plan and apply for the spike guest.
3. Any `.github/workflows/` or `deploy/` change for scheduled drift jobs.

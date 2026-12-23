# Integrator execution plan

Follow-on plan for [ARCHITECTURE-INTEGRATOR.md](./ARCHITECTURE-INTEGRATOR.md). Track progress by phase; each phase ends with a concrete exit check.

---

## Phase 0 — Foundations (now → ~1 session)

| #   | Task                                                        | Exit check                      | Status                                                               |
| --- | ----------------------------------------------------------- | ------------------------------- | -------------------------------------------------------------------- |
| 0.1 | Hub S3 state healthy                                        | `terraform plan` envs/lab clean | Done                                                                 |
| 0.2 | Scoped IAM user `papita-tf-state`; keys in a GH Environment | List bucket with new user       | Done                                                                 |
| 0.3 | Self-hosted runner `papita-lab`                             | Runner online                   | **Done** — `papita-lab-Nkwn-PC` + user systemd                       |
| 0.4 | MCP reconcile → `live_reconciled=true`                      | Meta flag true                  | **Done** (2026-09-21) — PVE 9.2.2, 4/4 nodes, storage + guests match |

**Deliverable:** trusted state + network path for CI.

---

## Phase 1 — MVP connector (validate + plan only)

| #   | Task                                        | Exit check                        | Status                        |
| --- | ------------------------------------------- | --------------------------------- | ----------------------------- |
| 1.1 | `connectors/iac.schema.json`                | Schema validates example manifest | Done                          |
| 1.2 | `.github/workflows/reusable-iac.yml`        | Callable; hub smoke workflow      | Done                          |
| 1.3 | `connectors/client-caller.workflow.yml`     | Template for clients              | Done                          |
| 1.4 | In-hub stack pattern (`.papita` + `infra/`) | Fixture plan green                | Done (now `stacks/misc-core`) |
| 1.5 | Stub `modules/qemu-guest`                   | validate/plan, no live VM         | Done                          |
| 1.6 | `docs/INTEGRATION.md` onboarding            | Documented                        | Done                          |

**Deliverable:** any client can call hub workflow and get a plan against hub contract without mutating Proxmox.

---

## Phase 2 — Apply path + pilot

| #   | Task                                                  | Exit check                                  | Status                                               |
| --- | ----------------------------------------------------- | ------------------------------------------- | ---------------------------------------------------- |
| 2.1 | Real `modules/qemu-guest` (clone + manage flag)       | Module validates; manage=false plan OK      | Done (no live VM yet)                                |
| 2.2 | Apply path in reusable-iac (blocked on GitHub-hosted) | Requires secrets + non-GH runner            | Done — hub-only gate                                 |
| 2.3 | Optional dispatch-apply                               | Hub clones client; plan/apply on papita-lab | **Done** — registry + Environment `papita-lab-apply` |
| 2.4 | Pilot client `save-ma-money` (external repo)          | Fixture plan via hub dispatch               | Done (scaffold; examples/ removed)                   |
| 2.5 | Client state key in S3                                | After first live apply                      | Pending                                              |

**Deliverable:** one real client workload on Proxmox via the integrator.

---

## Phase 3 — Harden & second client

| #   | Task                                                            | Exit check                          |
| --- | --------------------------------------------------------------- | ----------------------------------- |
| 3.1 | VMID registry (YAML in hub) + CI collision check                | Duplicate VMID fails validate       |
| 3.2 | Scoped IAM policy per client prefix (optional)                  | Least privilege on `clients/<id>/*` |
| 3.3 | Pilot #2: Piggies-VetPharma-Track                               | Second tenant on same pattern       |
| 3.4 | PR plan comments / artifact retention                           | Reviewers see plan without SSH      |
| 3.5 | Tag reusable workflows `v1` / `v1.x`; changelog contract breaks | Clients pin `@v1`                   |

**Deliverable:** multi-client platform connector with versioned API.

---

## Phase 4 — Stretch (only if needed)

- ~~Terraformer / sandbox prove-then-destroy~~ — sandbox skipped; **Terraformer GHA autoplan** adopted ([TERRAFORMER.md](./TERRAFORMER.md)); FOSS policy + dry-run remain
- LXC module, DNS, NFS mount helpers
- Promotion lab → staging keys
- Expand OPA/Conftest beyond WorkloadRequest (plan JSON) when needed

---

## Suggested execution order (next prompts)

1. ~~Scaffold Phase 1~~ — done.
2. ~~Stand up `papita-lab` runner~~ — done.
3. ~~PR plan merge gate~~ — `.github/workflows/terraform.yml` + `docs/CI.md`.
4. Apply-on-main + qemu-guest pilot (needs template `clone_vmid`).

---

## Success metrics

| Metric                                        | Target                                       |
| --------------------------------------------- | -------------------------------------------- |
| Time to onboard new client                    | &lt; 1 day (manifest + caller + first plan)  |
| Secrets in client repos for Proxmox/AWS state | Zero for apply-via-dispatch path             |
| Hub `spoke_contract` breakage                 | Semver / `contract_version` bump + changelog |
| Accidental infra guest recreation (100/101)   | Never                                        |

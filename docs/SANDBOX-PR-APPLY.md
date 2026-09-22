# Sandboxed PR apply (ephemeral prove-then-destroy)

## Problem

`terraform plan` on PRs misses apply-time failures (provider errors, partial creates,
Proxmox quirks). Applying the PR against **production** MinIO state would mutate live
guests (e.g. misc-core VMID 230). We need a way to **prove apply works**, then
**always leave the lab as it was** relative to production.

## Framework research (short)

| Option                                                    | Fit for this lab                                                                                       | Verdict                                                           |
| --------------------------------------------------------- | ------------------------------------------------------------------------------------------------------ | ----------------------------------------------------------------- |
| **Atlantis**                                              | Mature PR comment UX; needs a long-running server + webhook; docs already deferred it                  | **Skip** — ops weight vs 1–2 spoke stacks                         |
| **Digger / OpenTaco**                                     | Runs Terraform inside GitHub Actions (no duplicate runners); apply-before-merge leaves changes applied | **Steal model** (Actions-native), **not** leave-applied semantics |
| **TFC / Spacelift / env0**                                | Strong ephemeral env features; SaaS + cost + network to Proxmox                                        | **Skip** for homelab                                              |
| **GHA + per-PR state key** (industry preview-env pattern) | Separate MinIO key, unique guest names/VMIDs, `apply` then `destroy` in `always`                       | **Adopt**                                                         |

Production apply remains **push to main only**. PR sandbox never writes
`clients/<id>/<env>/terraform.tfstate`.

## Isolation model

1. **State:** `clients/<client_id>/<env>/pr-<N>/terraform.tfstate` (override via
   `terraform init -backend-config=key=…`). Guards refuse keys without `/pr-<N>/`
   and refuse equality with the production key.
2. **Guests:** `TF_VAR_sandbox_pr=<N>` → unique name `misc-core-pg-pr-<N>`, VMID
   band **850–899** (CI picks a free slot via Proxmox preflight), IP derived from VMID,
   disks **8G/8G** (not prod 16/128).
3. **Concurrency:** group `papita-lab-tf` shared by sandbox apply and main
   `tf-apply` so they never hit Proxmox/MinIO at the same time.

“Rollback to main” here means: **production state and production guests are never
touched**; ephemeral resources are destroyed so the cluster matches the pre-PR
baseline aside from any manual break-glass leftovers.

## CI wiring

| Piece                                                            | Role                                                      |
| ---------------------------------------------------------------- | --------------------------------------------------------- |
| `sandbox_apply_on_pr: true` in `connectors/stacks.registry.yaml` | Opt stack into sandbox matrix                             |
| `.github/scripts/resolve_stacks.py`                              | Emits `sandbox_matrix` / `sandbox_count`                  |
| `.github/workflows/tf-sandbox-apply.yml`                         | Self-hosted apply → **always** destroy                    |
| `.github/scripts/tf_sandbox_apply.sh`                            | Guards, VMID preflight, init/plan/apply/destroy           |
| `.github/workflows/terraform.yml` → `sandbox-apply`              | Mandatory PR job after validate/live plan                 |
| `.github/workflows/tf-sandbox-cleanup.yml`                       | Destroy-only on PR `closed` using **default-branch** code |

**Mandatory gate:** when a PR selects a `sandbox_apply_on_pr` stack, sandbox
apply+destroy must succeed or `terraform-gate` fails (Dependabot is exempt).
Failed apply **or** failed destroy fails the gate.

## Operator checklist

1. Enable `sandbox_apply_on_pr: true` on the stack (misc-core already).
2. Open a PR that touches that stack’s paths.
3. Watch Actions: plan → apply → destroy; sticky PR comment summarizes.
4. If destroy fails: check Proxmox for `*-pr-<N>` / VMID 850–899 and MinIO key
   `…/pr-<N>/terraform.tfstate`; re-run cleanup workflow or destroy by hand.
5. Merge only after `terraform-gate` is green; lasting apply still happens on main.

## Rejected alternative

**Apply PR on production state, then re-apply `main`.** Proves the exact merge
diff, but races with other applies, can outage live Postgres, and partial failure
is hard to unwind. Not used.

# Sandboxed PR apply — SUPERSEDED

> **Status:** superseded 2026-09-22. Mandatory PR sandbox apply+destroy was removed
> from `terraform.yml` after repeated CI failures (VMID preflight/`TF_VAR` pollution,
> long OCI pulls on self-hosted runners, fragile destroy). Merge confidence now comes
> from **live plan + apply dry-run + FOSS policy gate** — see [policy/README.md](../policy/README.md)
> and [CI.md](./CI.md).

## Why it existed

`terraform plan` on PRs misses apply-time failures. Applying against the production S3
state would mutate live guests. The sandbox used a separate state key + VMID band
850–899, then always destroyed.

## Why it was replaced

| Issue                                                         | Effect                                    |
| ------------------------------------------------------------- | ----------------------------------------- |
| Proxmox VMID preflight warnings leaked into `TF_VAR_*`        | Plan failed (`sandbox_vmid` not a number) |
| Full OCI image pull/upload per PR                             | 15–45m jobs; runner contention with apply |
| Destroy always required for gate green                        | Partial failures left orphans + red gates |
| Atlantis/Terrakube ops weight already rejected for 1–2 stacks | Same class of “long-lived apply platform” |

## Replacement (adopted)

| Tool                 | Verdict | Where                                              |
| -------------------- | ------- | -------------------------------------------------- |
| OPA / Conftest       | Adopt   | `policy/iac/` + `.github/workflows/tf-policy.yml`  |
| Checkov              | Adopt\* | same (`CHECKOV_SOFT_FAIL=1` until noise tuned)     |
| Trivy config         | Adopt   | tfsec successor; no SARIF required                 |
| Infracost            | Skip    | not useful for Proxmox/custom resources            |
| Apply dry-run script | Harden  | `tfplan_apply_dry_run.sh` now hard-fails live plan |
| Atlantis / Terrakube | Skip    | unchanged                                          |
| tfsec                | Skip    | use Trivy                                          |
| terraform-compliance | Defer   | BDD overhead vs 1 spoke                            |

\*Soft-fail until Proxmox-specific Checkov noise is curated.

## Historical design (archive)

Isolation model (no longer wired into the orchestrator):

1. State: `clients/<id>/<env>/pr-<N>/terraform.tfstate`
2. Guests: `TF_VAR_sandbox_pr` → VMID 850–899, 8G/8G disks
3. Scripts left for break-glass: `.github/scripts/tf_sandbox_apply.sh`,
   `.github/workflows/tf-sandbox-*.yml` (not called from `terraform.yml`)

Do **not** re-enable `sandbox_apply_on_pr: true` without fixing the VMID preflight
contract and OCI cache story.

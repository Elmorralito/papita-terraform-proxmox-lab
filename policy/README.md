# Policy-as-code (OPA / Conftest)

FOSS merge-time gates that **replaced** mandatory PR sandbox apply+destroy
([docs/SANDBOX-PR-APPLY.md](../docs/SANDBOX-PR-APPLY.md) — superseded).

| Tool                           | Role                               | Gate                                                                                               |
| ------------------------------ | ---------------------------------- | -------------------------------------------------------------------------------------------------- |
| **OPA via Conftest**           | Custom rules on `.papita/iac.yaml` | Hard fail. Production manifests stay out of VMID 850–899; `spec.sandbox: true` must use that band. |
| **Checkov**                    | Built-in Terraform IaC policies    | Soft fail\* (per-root: stacks/modules/envs)                                                        |
| **Trivy** (config only)        | Misconfig scan (tfsec successor)   | Hard fail (HIGH/CRITICAL); path-scoped exceptions in [`.trivyignore.yaml`](../.trivyignore.yaml)   |
| **Apply dry-run**              | Planfile readiness + tag charset   | Hard fail (live plan)                                                                              |
| **Terraformer** (GHA autoplan) | Adopt                              | `terraformer.yaml` + `terraformer-plan.yml` ([docs/TERRAFORMER.md](../docs/TERRAFORMER.md))        |
| Infracost                      | Cloud cost estimates               | **Skip** (Proxmox/custom resources unsupported)                                                    |
| Terraformer / Terrakube server | Defer                              | optional self-hosted bot later                                                                     |
| tfsec                          | Merged into Trivy                  | **Skip**                                                                                           |
| terraform-compliance           | BDD framework                      | **Defer**                                                                                          |

\*Checkov soft-fails until Proxmox-specific noise is tuned (`skip_check` / hard-fail).

## Local

```bash
# Conftest (script downloads the pinned release)
/bin/bash .github/scripts/tf_policy_gate.sh

# Or with a local install:
conftest test --policy policy/iac stacks/misc-core/.papita/iac.yaml stacks/spike-compose-agents/.papita/iac.yaml
```

## CI

`.github/workflows/tf-policy.yml` is called from `terraform.yml` (no secrets).
Required for `terraform-gate` when `tf=true` and validate succeeded.

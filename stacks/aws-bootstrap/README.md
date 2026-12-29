# aws-bootstrap

Account foundation for the public-exposure design on the Free plan (see
`docs/PUBLIC-EXPOSURE.md` Amendment A).

Manages:

- the Terraform state S3 bucket (imported; already created)
- `papita-boundary` permissions boundary
- CI IAM users `papita-tf-state`, `papita-tf-plan`, `papita-tf-apply-aws` (no OIDC;
  access keys are created out-of-band and stored only in GitHub Environments).
  `papita-tf-state` can also read the SecureString parameters under
  `/papita/lab/cloud-backup/` for TrueNAS Cloud Backup.
- *(Removed in P5: `papita-eso` for retired K8s External Secrets Operator.)*
- Path-scoped Compose `ssm-sync` users (H3). Keys are created out-of-band and
  seeded onto guests; they never appear in Git or Terraform state outputs.

| User | SSM prefixes |
| --- | --- |
| `papita-ssm-sync-piggies-prod` | `/papita/lab/piggies/prod` |
| `papita-ssm-sync-smm-prod` | `/papita/lab/save-ma-money/prod` |
| `papita-ssm-sync-hatchet-prod` | `/papita/lab/hatchet/prod` |
| `papita-ssm-sync-edge-prod` | `/papita/lab/edge`, `/papita/lab/tailscale` |

Each user can read only those prefixes. A piggies key cannot read the
save-ma-money path. Caddy DNS-01 lives in `aws-edge` next to the hosted zone.
TrueNAS Cloud Backup stays on `papita-lab-backup-writer` in `app-object-storage`.

H3 names-only SSM inventory (2026-12-27): `/papita/lab/piggies/prod/*`,
`/papita/lab/edge/*`, `/papita/lab/tailscale/k8s-public-gw-auth`, and
`/papita/lab/ghcr-pull` exist. `/papita/lab/save-ma-money/prod/*` and
`/papita/lab/hatchet/prod/*` are still empty (save-ma-money copy deferred;
Hatchet Lite copy deferred). Empty prefixes do not block creating the IAM users.

Does **not** create (deferred on Free):

- OIDC provider
- MFA-gated human/agent roles (`papita-owner`, `papita-admin`, `papita-agent-ro`, …)
- WAF, flat-rate plan, Route 53 Domains

## Apply (owner only)

```bash
cd stacks/aws-bootstrap/infra
export AWS_PROFILE=Proxmox-AWS-Agent
cp backend.hcl.example backend.hcl
terraform init -reconfigure -backend-config=backend.hcl
# First time only: import existing resources (see infra/IMPORT.md)
terraform plan
terraform apply
```

Access keys for the three users are **not** created by Terraform. After apply:

```bash
aws iam create-access-key --user-name papita-tf-plan
# store in GitHub Environment secrets; rotate ≤ 90 d
```

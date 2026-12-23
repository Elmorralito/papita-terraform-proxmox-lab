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

# app-object-storage

Durable **application** object storage for Piggies receipt/attachment PDFs
(`Elmorralito/Piggies-VetPharma-Track#178`). Lab counterpart:
[`#94`](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/94).

## Backend decision (DEC)

**AWS S3 in selected Region `us-east-2`**, SSE-S3, private bucket, dedicated IAM
user. Not the Terraform state bucket. Not MinIO-as-state (decommissioned).

TrueNAS/PVE MinIO was rejected for lab now: no S3 app is running on TrueNAS
today, and HTTPS egress from `k8s-ha` already reaches AWS for Cognito. The app
adapter remains S3-compatible (`DOCUMENT_S3_ENDPOINT_URL`) if residency later
requires an on-prem endpoint.

## What this stack manages

- Private app document bucket (Block Public Access, BucketOwnerEnforced, versioning)
- Default encryption **SSE-S3 (AES256)**; PutObject IAM requires SSE-S3
- Optional sibling **access-logs** bucket (`enable_access_logging`, default true)
- Lifecycle: abort incomplete multipart uploads; expire noncurrent versions
  (migration rollback window). **No** age-based deletion of current objects —
  retention purge is app-driven (REQ-RI-14 / DEC-RI-7)
- Least-privilege IAM user `papita-piggies-docs` (prefixes `ri/*` and `po/*`), including
  `DeleteObjectVersion` / `ListBucketVersions` for retention purge on a versioned bucket
- Bucket name defaults to `papita-piggies-docs-<account_id>-<region>` when
  `document_bucket_name` is left empty
- Terraform outputs for bucket name/ARN/region/endpoint and IAM user ARN
- Private lab backup bucket `papita-lab-backups-<account_id>-<region>` and IAM user
  `papita-lab-backup-writer` for TrueNAS Cloud Backup of the system config export
  under `truenas-config/`. Dataset snapshot prefixes are not writable.
  The writer can list bucket names, because TrueNAS Cloud Backup calls
  `s3:ListAllMyBuckets`, and it can prune current objects but cannot delete
  object versions. Restic `keep_last` owns current-object retention. The
  `pg-basebackup/` prefix is not writable.
  H3 keeps this writer. A Postgres WAL prefix writer waits until CT-PG archives
  to S3; do not widen `papita-lab-backup-writer` for that.

Tenant isolation under `ri/*` / `po/*` is **application-enforced** (one workload IAM identity).
Rotate `papita-piggies-docs` keys ≤ 90 d; treat Secret compromise as full-prefix exposure.

Does **not** create access keys (same pattern as `papita-tf-*`): create out of
band and store only in GitHub Environments / cluster Secrets.

## Apply (owner only)

Free-plan projects: no OIDC. Use the managed login profile.

```bash
cd stacks/app-object-storage/infra
export AWS_PROFILE=Proxmox-AWS-Agent
eval "$(aws configure export-credentials --profile Proxmox-AWS-Agent --format env)"
cp backend.hcl.example backend.hcl
terraform init -reconfigure -backend-config=backend.hcl
terraform plan
terraform apply
```

After apply:

```bash
aws iam create-access-key --user-name papita-piggies-docs
# Store AccessKeyId / SecretAccessKey in:
#   - GitHub Environment used by dispatch-helm-deploy (piggies-vetpharma-track), and/or
#   - cluster Secret piggies-vetpharma-app keys:
#       DOCUMENT_STORE_BACKEND=s3
#       DOCUMENT_S3_BUCKET=<terraform output document_bucket_name>
#       DOCUMENT_S3_REGION=us-east-2
#       DOCUMENT_S3_ACCESS_KEY_ID=...
#       DOCUMENT_S3_SECRET_ACCESS_KEY=...
# Rotate ≤ 90 d. Never commit keys.
```

Confirm spend limit / Free credits in AWS Settings > Billing before apply.
Estimate: well under $1/mo at lab PDF volume; main win is smaller misc-core
Postgres backups/WAL.

`document_bucket_name` is validated so it cannot equal / look like the Terraform
state bucket. Bucket policy denies `DeleteBucket` / public-access / versioning
changes except the break-glass AccountFullAccessRole (same pattern as
`aws-bootstrap` state).

Hub CI plan needs `iam:GetPolicy` / `GetPolicyVersion` on `papita-tf-plan` to
refresh `data.aws_iam_policy.boundary` — applied via `stacks/aws-bootstrap`
(re-apply bootstrap if Terraformer hub plan fails on GetPolicy).

## Network path (`k8s-ha`)

Pods already allow HTTPS egress to the public internet (except RFC1918 /
tailnet) when `networkPolicy.external.httpsEnabled=true`. S3 uses `:443` to
`s3.us-east-2.amazonaws.com` (and regional dualstack endpoints). No pfSense
LAN pin required. Receipt-extract workers must be on that HTTPS allow list
(see app chart NetworkPolicy).

## Isolation from TF state

- State key: `aws/app-object-storage/lab/terraform.tfstate` (under existing
  `aws/` prefix for `papita-tf-plan` / `papita-tf-apply-aws`)
- App bucket ACLs/policies never grant `papita-tf-state` or the state bucket
- App IAM user cannot touch the state bucket

## Cross-links

- Upstream app: `Elmorralito/Piggies-VetPharma-Track#178`
- Helm path: `docs/HELM-INTEGRATOR.md`, `connectors/helm.clients.registry.yaml`
  (`piggies-vetpharma-track`)
- Patterns borrowed from: `stacks/aws-bootstrap/` (SSE-S3, BPA, ownership) —
  **template only**

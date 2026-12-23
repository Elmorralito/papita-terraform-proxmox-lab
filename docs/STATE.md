# State management for papita-terraform-proxmox-lab

## Current

| Item        | Value                                                                                                                                  |
| ----------- | -------------------------------------------------------------------------------------------------------------------------------------- |
| Backend     | AWS S3 (`backend "s3" {}`)                                                                                                             |
| Bucket      | `papita-project-tfstate-946033678981-us-east-2-an`                                                                                     |
| Region      | `us-east-2`                                                                                                                            |
| Encryption  | SSE-S3 (`encrypt = true`)                                                                                                              |
| Locking     | `use_lockfile = true` (Terraform ≥ 1.11)                                                                                               |
| Hub key     | `proxmox-lab/lab/terraform.tfstate`                                                                                                    |
| Client keys | `clients/<client_id>/<env>/terraform.tfstate`                                                                                          |
| PR sandbox  | **Superseded** — key pattern `…/pr-<N>/terraform.tfstate` retained only for break-glass ([SANDBOX-PR-APPLY.md](./SANDBOX-PR-APPLY.md)) |
| Git         | never commit `*.tfstate`, `backend.hcl`, `.secrets/`                                                                                   |

## Credentials

Do not put access keys in git, in `backend.hcl`, or in the state bucket.

| Where            | How                                                                                                                                                                                                                                                                                                                  |
| ---------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| This workstation | `AWS_PROFILE=Proxmox-AWS-Agent` (`aws login`). No keys in the shell history.                                                                                                                                                                                                                                         |
| GitHub Actions   | Environment `papita-tf-state` secrets `AWS_TF_STATE_ACCESS_KEY_ID` and `AWS_TF_STATE_SECRET_ACCESS_KEY` for IAM user `papita-tf-state`. That user can only list and read/write objects in the state bucket. They are not repository secrets. Pull request workflows select `papita-ci-open` and do not receive them. |

```bash
export AWS_PROFILE=Proxmox-AWS-Agent
cd envs/lab
cp backend.hcl.example backend.hcl
terraform init -reconfigure -backend-config=backend.hcl
terraform plan
```

## Security

- The bucket blocks public access, denies non-TLS requests, and expires noncurrent versions after 90 days.
- CI must not reuse these credentials as `AWS_ACCESS_KEY_ID` for any other AWS workload.
- Treat state as secret. It can contain sensitive attributes.
- The state key was rotated on 2026-10-19. Rotate it again by 2027-01-17, and after any workflow change that could have printed it.
- This GitHub plan cannot require a reviewer on an environment. The control is that `pull_request` jobs never select `papita-tf-state`. `terraformer apply` (alias `atlantis apply`) does.

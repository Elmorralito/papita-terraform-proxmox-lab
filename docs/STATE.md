# State management for papita-terraform-proxmox-lab

## Current

| Item        | Value                                                                                                                                         |
| ----------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| Backend     | MinIO S3 API (`backend "s3" {}` in `envs/lab`)                                                                                                |
| Endpoint    | Tailscale `http://100.81.26.61:9000` (LAN `172.16.0.99:9000`)                                                                                 |
| Bucket      | `papita-tfstate`                                                                                                                              |
| Hub key     | `proxmox-lab/lab/terraform.tfstate`                                                                                                           |
| Client keys | `clients/<client_id>/<env>/terraform.tfstate`                                                                                                 |
| PR sandbox  | `clients/<client_id>/<env>/pr-<N>/terraform.tfstate` (ephemeral 8G/8G guests, VMID 850–899; see [SANDBOX-PR-APPLY.md](./SANDBOX-PR-APPLY.md)) |
| Lockfile    | Commit `envs/lab/.terraform.lock.hcl`                                                                                                         |
| Git         | never commit `*.tfstate`, `backend.hcl`, `.secrets/`                                                                                          |

## Credentials

| Identity      | Role                                                   |
| ------------- | ------------------------------------------------------ |
| `papita-tf`   | Terraform / CI — bucket-scoped policy `papita-tfstate` |
| `raspi_admin` | MinIO root breakglass only — do not use in Terraform   |

Local keys (gitignored): `.secrets/minio-tf.env`

```bash
set -a && source .secrets/minio-tf.env && set +a
cd envs/lab
cp backend.hcl.example backend.hcl   # if needed
terraform init -reconfigure -backend-config=backend.hcl
terraform plan
```

Add the same values as GitHub Actions secrets `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY`.

## Security

- Prefer `AWS_*` env over keys in `backend.hcl`.
- Rotate MinIO root away from the install password when convenient.
- Restrict API to lab LAN / Tailscale; runner docs: [RUNNER.md](./RUNNER.md).
- After guest modules: treat state as secret (may contain sensitive attrs).

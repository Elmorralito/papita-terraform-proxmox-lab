# State management for papita-terraform-proxmox-lab

## Current (MVP)

| Item     | Value                                   |
| -------- | --------------------------------------- |
| Backend  | `local` → `envs/lab/terraform.tfstate`  |
| Locking  | Process-local only (no DynamoDB/Consul) |
| Git      | `*.tfstate` ignored — never commit      |
| Lockfile | Commit `envs/lab/.terraform.lock.hcl`   |

Local state is OK while only this workstation writes outputs. **Do not** point other repos at a laptop path for production spokes.

## Target (multi-spoke hub) — MinIO on QDevice

Live MinIO (installed on `172.16.0.99` / Tailscale `100.81.26.61`, beside `corosync-qnetd`):

| Item            | Value                                                               |
| --------------- | ------------------------------------------------------------------- |
| API             | `:9000`                                                             |
| Console         | `:9001`                                                             |
| Bucket          | `papita-tfstate`                                                    |
| Creds (install) | `raspi_admin` / `raspi_admin` — **rotate ASAP**; prefer `AWS_*` env |

1. Copy `envs/lab/backend.hcl.example` → `envs/lab/backend.hcl` (gitignored).
2. Change `envs/lab/backend.tf` to:

```hcl
terraform {
  backend "s3" {}
}
```

3. Migrate:

```bash
cd envs/lab
export AWS_ACCESS_KEY_ID=raspi_admin
export AWS_SECRET_ACCESS_KEY=raspi_admin
terraform init -migrate-state -backend-config=backend.hcl
```

4. Spokes use the same bucket/key prefix pattern (see `examples/consumer-app`).

## Security

- No tokens in state for MVP (facts only). After guest modules: treat state as secret.
- Prefer env-based credentials for S3 (`AWS_*`) over keys inside `backend.hcl`.
- Rotate MinIO root away from the install password; restrict API to lab LAN / Tailscale.
- Encrypt bucket at rest if/when you move off SD-card MinIO.

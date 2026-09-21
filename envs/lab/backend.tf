# Remote state: MinIO S3 API on QDevice (172.16.0.99 / Tailscale).
# Config lives in backend.hcl (gitignored) — see backend.hcl.example and docs/STATE.md.
#
#   cp backend.hcl.example backend.hcl
#   export AWS_ACCESS_KEY_ID=raspi_admin AWS_SECRET_ACCESS_KEY=raspi_admin
#   terraform init -migrate-state -backend-config=backend.hcl

terraform {
  backend "s3" {}
}

# Remote state: AWS S3 in us-east-2.
# Config lives in backend.hcl (gitignored) — see backend.hcl.example and docs/STATE.md.
#
#   cp backend.hcl.example backend.hcl
#   export AWS_PROFILE=Proxmox-AWS-Agent
#   terraform init -migrate-state -backend-config=backend.hcl

terraform {
  backend "s3" {}
}

# Remote state isolated from guest stacks. Copy backend.hcl.example to backend.hcl.
# Never put access keys or TrueNAS API keys in backend.hcl.

terraform {
  backend "s3" {}
}

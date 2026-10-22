# Remote state in the bootstrap-managed S3 bucket.
# Local:  export AWS_PROFILE=Proxmox-AWS-Agent
#         eval "$(aws configure export-credentials --profile Proxmox-AWS-Agent --format env)"
# Never put access keys in backend.hcl.

terraform {
  backend "s3" {}
}

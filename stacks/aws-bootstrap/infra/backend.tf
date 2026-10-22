# Remote state in the same S3 bucket this stack manages.
# Chicken-and-egg is resolved: the bucket already exists (created out of band).
# Local:  export AWS_PROFILE=Proxmox-AWS-Agent
# Never put access keys in backend.hcl.

terraform {
  backend "s3" {}
}

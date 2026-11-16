# Remote state under the existing aws/ prefix (papita-tf-plan / papita-tf-apply-aws).
# Local:  export AWS_PROFILE=Proxmox-AWS-Agent
# Never put access keys in backend.hcl.

terraform {
  backend "s3" {}
}

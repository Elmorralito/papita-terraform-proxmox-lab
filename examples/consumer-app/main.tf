# Example spoke: reads hub outputs via local state path (MVP) or S3 (after docs/STATE.md).
# Requires hub apply first:  make -C ../.. apply   OR  cd ../../envs/lab && terraform apply

terraform {
  required_version = ">= 1.9.0"
}

data "terraform_remote_state" "papita_lab" {
  backend = "local"
  config = {
    path = "../../envs/lab/terraform.tfstate"
  }
}

locals {
  lab = data.terraform_remote_state.papita_lab.outputs.spoke_contract
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "default_bridge" {
  value = local.lab.default_bridge
}

output "storage_main" {
  value = local.lab.storage_ids.main
}

output "contract_version" {
  value = local.lab.contract_version
}

output "live_reconciled" {
  value = local.lab.live_reconciled
}

# After modules/qemu-guest exists:
# module "app_vm" {
#   source  = "../../modules/qemu-guest"
#   vmid    = 200
#   name    = "my-app"
#   node    = local.lab.entry_node
#   bridge  = local.lab.default_bridge
#   storage = local.lab.storage_ids.main
# }

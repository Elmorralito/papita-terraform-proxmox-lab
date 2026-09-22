terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.73.0"
    }
  }
}

variable "use_fixture" {
  type    = bool
  default = true
}

variable "use_remote_state" {
  type    = bool
  default = false
}

variable "manage" {
  type    = bool
  default = false
}

variable "clone_vmid" {
  type    = number
  default = null
}

variable "minio_endpoint" {
  type    = string
  default = "http://100.81.26.61:9000"
}

variable "proxmox_endpoint" {
  type    = string
  default = null
}

provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://127.0.0.1:8006/")
  api_token = coalesce(var.proxmox_api_token, "ci@pve!ci=00000000-0000-0000-0000-000000000000")
  insecure  = true
}

variable "proxmox_api_token" {
  type      = string
  sensitive = true
  default   = null
}

data "terraform_remote_state" "papita_lab" {
  count   = var.use_fixture ? 0 : (var.use_remote_state ? 1 : 0)
  backend = "s3"
  config = {
    bucket                      = "papita-tfstate"
    key                         = "proxmox-lab/lab/terraform.tfstate"
    region                      = "us-east-1"
    endpoints                   = { s3 = var.minio_endpoint }
    skip_credentials_validation = true
    skip_requesting_account_id  = true
    skip_metadata_api_check     = true
    skip_region_validation      = true
    use_path_style              = true
  }
}

locals {
  fixture = jsondecode(file("${path.module}/../../consumer-app/infra/spoke_contract.fixture.json"))
  # jsonencode/decode keeps fixture vs remote object types aligned for Terraform.
  lab = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )
}

module "smm_api" {
  source = "../../../modules/qemu-guest"

  vmid       = 220
  name       = "smm-api"
  node       = local.lab.entry_node
  bridge     = local.lab.default_bridge
  storage    = local.lab.storage_ids.main
  cores      = 2
  memory_mb  = 4096
  disk_gb    = 40
  tags       = ["project=save-ma-money", "role=api", "env=lab"]
  manage     = var.manage
  clone_vmid = var.clone_vmid
}

output "planned_guest" {
  value = module.smm_api.planned_guest
}

output "cluster_name" {
  value = local.lab.cluster_name
}

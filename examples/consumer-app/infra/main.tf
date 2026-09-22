data "terraform_remote_state" "papita_lab" {
  count = var.use_fixture ? 0 : (var.use_remote_state ? 1 : 0)

  backend = "s3"
  config = {
    bucket                      = var.hub_state_bucket
    key                         = var.hub_state_key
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
  fixture = jsondecode(file("${path.module}/spoke_contract.fixture.json"))
  # jsonencode/decode keeps fixture vs remote object types aligned for Terraform.
  lab = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )

  storage_map = {
    main      = local.lab.storage_ids.main
    media     = local.lab.storage_ids.media
    logs      = local.lab.storage_ids.logs
    local-lvm = "local-lvm"
  }

  # Mirrors examples/consumer-app/.papita/iac.yaml demo-api asset (Phase 1 stub).
  demo = {
    name      = "demo-api"
    vmid      = 210
    cores     = 2
    memory_mb = 2048
    disk_gb   = 32
    storage   = "main"
    bridge    = "default"
    tags      = ["project-consumer-app", "role-api", "env-lab"]
  }

  bridge = local.demo.bridge == "default" ? local.lab.default_bridge : local.demo.bridge
}

module "demo_api" {
  source = "../../../modules/qemu-guest"

  vmid      = local.demo.vmid
  name      = local.demo.name
  node      = local.lab.entry_node
  bridge    = local.bridge
  storage   = local.storage_map[local.demo.storage]
  cores     = local.demo.cores
  memory_mb = local.demo.memory_mb
  disk_gb   = local.demo.disk_gb
  tags      = local.demo.tags
  manage    = false
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "contract_version" {
  value = try(local.lab.contract_version, "1")
}

output "live_reconciled" {
  value = local.lab.live_reconciled
}

output "planned_guest" {
  value = module.demo_api.planned_guest
}

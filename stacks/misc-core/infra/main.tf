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
  lab = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )
}

module "postgres" {
  source = "../../../modules/misc-core"

  vmid                      = 230
  name                      = "misc-core-postgres"
  node                      = local.lab.entry_node
  bridge                    = local.lab.default_bridge
  storage                   = local.lab.ha_disk_storage
  oci_datastore_id          = local.lab.storage_ids.media
  ha_nodes                  = try(local.lab.ha_nodes, [for n, _ in local.lab.nodes : n])
  lan_gateway               = local.lab.network.lan_gateway
  lan_cidr                  = local.lab.network.lan_cidr
  ipv4_address              = var.ipv4_address
  dns_servers               = [local.lab.network.lan_gateway]
  manage                    = var.manage
  credential_rotation_epoch = var.credential_rotation_epoch
  postgres_oci_reference    = var.postgres_oci_reference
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
  value = module.postgres.planned_guest
}

output "postgres" {
  value = module.postgres.postgres
}

output "postgres_credentials" {
  value     = module.postgres.postgres_credentials
  sensitive = true
}

output "credentials_rotation" {
  value = module.postgres.credentials_rotation
}

output "oci_image_id" {
  value = module.postgres.oci_image_id
}

output "ha_group" {
  value = try(local.lab.ha_group, null)
}

output "ha_nodes" {
  value = try(local.lab.ha_nodes, [for n, _ in local.lab.nodes : n])
}

output "ha_rule" {
  value = module.postgres.ha_rule
}

output "ha_disk_storage" {
  value = local.lab.ha_disk_storage
}

output "media_storage" {
  value = local.lab.storage_ids.media
}

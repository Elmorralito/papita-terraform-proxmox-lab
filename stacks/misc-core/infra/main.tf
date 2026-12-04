data "terraform_remote_state" "papita_lab" {
  count = var.use_fixture ? 0 : (var.use_remote_state ? 1 : 0)

  backend = "s3"
  config = {
    bucket  = var.hub_state_bucket
    key     = var.hub_state_key
    region  = "us-east-2"
    encrypt = true
  }
}

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  fixture = jsondecode(file("${path.module}/spoke_contract.fixture.json"))
  # Hub state is plan-only, so its nodes map can still name a removed hypervisor.
  # Membership and entry node always come from modules/cluster-facts.
  contract = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )
  lab = merge(local.contract, {
    nodes      = module.cluster_facts.nodes
    ha_nodes   = module.cluster_facts.ha.nodes
    entry_node = module.cluster_facts.entry_node
  })

  # PR sandbox: isolate from production guests (docs/SANDBOX-PR-APPLY.md).
  sandbox = var.sandbox_pr != null
  # Prefer CI-chosen free VMID; else PR-derived slot in 850–899 (50 slots).
  guest_vmid = local.sandbox ? coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50)) : 230
  guest_name = local.sandbox ? "misc-core-pg-pr-${var.sandbox_pr}" : "misc-core-postgres"
  # Map IP last octet from VMID so slot and address stay aligned (150–199).
  guest_ipv4      = local.sandbox ? "172.16.20.${local.guest_vmid - 700}/16" : var.ipv4_address
  guest_oci_fname = local.sandbox ? "postgres-pr-${var.sandbox_pr}.tar" : "postgres-18-oci.tar"
  # Homelab-safe sizes for ephemeral prove-then-destroy (prod stays 16/128 via module defaults).
  guest_root_disk_gb = local.sandbox ? 8 : null
  guest_data_disk_gb = local.sandbox ? 8 : null
}

module "postgres" {
  source = "../../../modules/misc-core"

  vmid                      = local.guest_vmid
  name                      = local.guest_name
  node                      = local.lab.entry_node
  bridge                    = local.lab.default_bridge
  storage                   = local.lab.ha_disk_storage
  oci_datastore_id          = local.lab.storage_ids.media
  ha_nodes                  = sort(keys(local.lab.nodes))
  lan_gateway               = local.lab.network.lan_gateway
  lan_cidr                  = local.lab.network.lan_cidr
  ipv4_address              = local.guest_ipv4
  dns_servers               = [local.lab.network.lan_gateway]
  manage                    = var.manage
  credential_rotation_epoch = var.credential_rotation_epoch
  postgres_oci_reference    = var.postgres_oci_reference
  postgres_oci_file_name    = local.guest_oci_fname
  root_disk_gb              = coalesce(local.guest_root_disk_gb, 16)
  data_disk_gb              = coalesce(local.guest_data_disk_gb, 128)
  backup_enabled            = !local.sandbox
  backup_storage            = local.lab.storage_ids.logs
}

# ONE-SHOT re-adoption (incident 2026-12-04, docs/MISC-CORE-RECOVERY.md): CT 230 was
# destroyed by an apply, then restored from vzdump with `pct restore`. The restored CT
# exists on pve-001 but is missing from state, so a plain apply would try to create
# VMID 230 and collide. Import it instead. Everything else in the module (OCI image,
# env bootstrap, HA resource/rule, backup job) is created fresh. Skipped for PR sandboxes
# (different VMID, nothing to adopt) and when manage = false.
# TODO: delete this block in a follow-up PR once the apply has succeeded.
import {
  for_each = var.manage && !local.sandbox ? toset(["ct"]) : toset([])

  to = module.postgres.proxmox_virtual_environment_container.postgres[0]
  id = "${local.lab.entry_node}/${local.guest_vmid}"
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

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
    nodes           = module.cluster_facts.nodes
    ha_nodes        = module.cluster_facts.ha.nodes
    entry_node      = module.cluster_facts.entry_node
    ha_disk_storage = module.cluster_facts.ha.shared_disk_storage_id
    last_verified   = module.cluster_facts.meta.last_verified
  })

  sandbox    = var.sandbox_pr != null
  guest_vmid = local.sandbox ? coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50)) : 231
  guest_name = local.sandbox ? "k8s-monitor-pr-${var.sandbox_pr}" : "k8s-monitor"
  guest_ipv4 = local.sandbox ? "172.16.20.${local.guest_vmid - 700}/16" : var.ipv4_address
  guest_disk = local.sandbox ? 16 : var.disk_gb
}

module "monitor" {
  source = "../../../modules/k8s-monitor"

  vmid         = local.guest_vmid
  name         = local.guest_name
  node         = local.lab.entry_node
  bridge       = local.lab.default_bridge
  storage      = local.lab.ha_disk_storage
  ha_nodes     = local.lab.ha_nodes
  lan_gateway  = local.lab.network.lan_gateway
  lan_cidr     = local.lab.network.lan_cidr
  ipv4_address = local.guest_ipv4
  dns_servers  = [local.lab.network.lan_gateway]
  manage       = var.manage && false # P5 decommission
  ostemplate   = var.ostemplate
  cores        = var.cores
  memory_mb    = var.memory_mb
  disk_gb      = local.guest_disk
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
  value = module.monitor.planned_guest
}

output "monitor" {
  value = module.monitor.monitor
}

output "ha_group" {
  value = try(local.lab.ha_group, null)
}

output "ha_nodes" {
  value = try(local.lab.ha_nodes, [for n, _ in local.lab.nodes : n])
}

output "ha_rule" {
  value = module.monitor.ha_rule
}

output "ha_disk_storage" {
  value = local.lab.ha_disk_storage
}

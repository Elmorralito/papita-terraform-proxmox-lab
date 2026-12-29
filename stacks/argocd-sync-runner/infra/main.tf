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
  guest_vmid = local.sandbox ? coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50)) : 233
  guest_name = local.sandbox ? "argocd-sync-runner-pr-${var.sandbox_pr}" : "argocd-sync-runner"
  guest_ipv4 = local.sandbox ? "172.16.20.${local.guest_vmid - 700}/16" : var.ipv4_address
  guest_disk = local.sandbox ? 8 : var.disk_gb
}

module "runner_ct" {
  source = "../../../modules/lxc-guest"

  vmid         = local.guest_vmid
  name         = local.guest_name
  node         = local.lab.entry_node
  bridge       = local.lab.default_bridge
  storage      = local.lab.ha_disk_storage
  ha_enabled   = !local.sandbox
  ha_nodes     = local.lab.ha_nodes
  ipv4_address = local.guest_ipv4
  ipv4_gateway = local.lab.network.lan_gateway
  dns_servers  = [local.lab.network.lan_gateway]
  manage       = var.manage && false # P5 decommission
  ostemplate   = var.ostemplate
  cores        = var.cores
  memory_mb    = var.memory_mb
  disk_gb      = local.guest_disk
  tags         = ["papita", "argocd-sync-runner", "github-runner"]
  description  = "Dedicated GitHub Actions runner (papita-argocd-sync) for Argo CD prod sync."
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "planned_guest" {
  value = module.runner_ct.planned_guest
}

output "ha_nodes" {
  value = try(local.lab.ha_nodes, [for n, _ in local.lab.nodes : n])
}

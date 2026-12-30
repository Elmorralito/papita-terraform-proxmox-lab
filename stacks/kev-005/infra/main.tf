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
    nodes         = module.cluster_facts.nodes
    ha_nodes      = module.cluster_facts.ha.nodes
    last_verified = module.cluster_facts.meta.last_verified
  })
}

module "kev_ct" {
  source = "../../../modules/lxc-guest"

  vmid         = 234
  name         = "kev-005"
  node         = var.node
  bridge       = local.lab.default_bridge
  storage      = var.storage
  ha_enabled   = false
  ha_nodes     = local.lab.ha_nodes
  ipv4_address = var.ipv4_address
  ipv4_gateway = local.lab.network.lan_gateway
  dns_servers  = [local.lab.network.lan_gateway]
  firewall     = true
  manage       = var.manage
  ostemplate   = var.ostemplate
  cores        = var.cores
  memory_mb    = var.memory_mb
  disk_gb      = var.disk_gb
  tags         = ["papita", "kev-005", "cuda", "gpu"]
  description  = "Kev-0.8B System One API on GTX 1050 CUDA (pve-005, :8009). GPU bind mounts live in /etc/pve/lxc/234.conf."
}

module "kev_firewall" {
  source = "../../../modules/pve-guest-firewall"

  manage = var.manage
  attach = true
  guests = {
    kev-005 = {
      node_name    = var.node
      container_id = 234
      group        = "kev-lab"
    }
  }
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "planned_guest" {
  value = module.kev_ct.planned_guest
}

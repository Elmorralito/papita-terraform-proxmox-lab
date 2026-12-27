/**
 * edge-gw CT-EDGE-A/B (H2 stub). Placeholder VMID/IP until P1 assigns facts.
 * manage is pinned false: Terraformer apply sets TF_VAR_manage=true, and H2
 * must stay a no-op. Caddy routes and Keepalived land in P1, not here.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab    = module.cluster_facts
  manage = false
  prefix = split("/", local.lab.network.lan_cidr)[1]
  # H2 placeholders only; P1 replaces VMID, node and address from facts.
  edges = {
    edge-a = { hostname = "edge-a", vmid = 260, hostnum = 60 }
    edge-b = { hostname = "edge-b", vmid = 261, hostnum = 61 }
  }
}

module "edge" {
  source   = "../../../modules/compose-guest"
  for_each = local.edges

  manage         = local.manage
  guest_kind     = "lxc"
  guest_template = null
  vmid           = each.value.vmid
  name           = each.value.hostname
  node           = local.lab.entry_node
  bridge         = local.lab.network.bridges.lan.name
  firewall_group = "edge"
  power          = "core"
  ipv4_address   = "${cidrhost(local.lab.network.lan_cidr, 20 * 256 + each.value.hostnum)}/${local.prefix}"
  ipv4_gateway   = local.lab.network.lan_gateway
  dns_servers    = [local.lab.network.lan_gateway]
}

output "planned_guests" {
  value = { for key, guest in module.edge : key => guest.planned_guest }
}

output "manage_pinned" {
  value = local.manage
}

output "ci_mode" {
  value = {
    use_fixture      = var.use_fixture
    use_remote_state = var.use_remote_state
    requested_manage = var.manage
  }
}

/**
 * CT-HATCHET (H2 stub). Placeholder VMID/IP until P1 assigns facts.
 * manage is pinned false: Terraformer apply sets TF_VAR_manage=true, and H2
 * must stay a no-op. Hatchet Lite and Caddy TLS land in P1, not here.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab    = module.cluster_facts
  manage = false
  prefix = split("/", local.lab.network.lan_cidr)[1]
}

module "hatchet" {
  source = "../../../modules/compose-guest"

  manage         = local.manage
  guest_kind     = "lxc"
  guest_template = null
  vmid           = 262
  name           = "hatchet"
  node           = local.lab.entry_node
  bridge         = local.lab.network.bridges.lan.name
  firewall_group = "stateful"
  power          = "core"
  ipv4_address   = "${cidrhost(local.lab.network.lan_cidr, 20 * 256 + 62)}/${local.prefix}"
  ipv4_gateway   = local.lab.network.lan_gateway
  dns_servers    = [local.lab.network.lan_gateway]
}

output "planned_guest" {
  value = module.hatchet.planned_guest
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

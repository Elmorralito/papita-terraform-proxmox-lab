/**
 * edge-gw CT-EDGE-A/B (P1). Pins golden template 0.1.1, VMID, and LAN address.
 * Honour var.manage: fixture/PR plans keep the default false (no API writes);
 * Terraformer apply sets TF_VAR_manage=true and creates the two guests.
 * Caddy routes, Keepalived, and the relay flip land after the guests exist.
 * The edge security group is tagged here; NIC group attach is a later step.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab            = module.cluster_facts
  manage         = var.manage
  prefix         = split("/", local.lab.network.lan_cidr)[1]
  guest_template = "truenas-nfs-media:vztmpl/papita-compose-guest-0.1.1.tar.zst"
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
  guest_template = local.guest_template
  vmid           = each.value.vmid
  name           = each.value.hostname
  node           = local.lab.entry_node
  bridge         = local.lab.network.bridges.lan.name
  storage        = "local-lvm"
  disk_gb        = 16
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

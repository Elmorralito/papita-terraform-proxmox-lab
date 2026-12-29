/**
 * edge-gw CT-EDGE-A/B (P1). Pins golden template 0.1.1, VMID, and LAN address.
 * Honour var.manage: fixture/PR plans keep the default false (no API writes);
 * Terraformer apply sets TF_VAR_manage=true and keeps the two guests.
 * Caddy and Keepalived templates live under stacks/edge-gw/config.
 * Guest SG attach defaults on so later applies keep the live edge group.
 * Set attach_edge_group=false only for an approved detach. The relay flip
 * lands in a later window.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab            = module.cluster_facts
  manage         = var.manage
  attach         = var.attach_edge_group
  prefix         = local.lab.compose_edge.prefix
  guest_template = "truenas-nfs-media:vztmpl/papita-compose-guest-0.1.1.tar.zst"
  edges          = local.lab.compose_edge.guests
  routes         = yamldecode(file("${path.module}/../config/routes.yaml")).routes
  apex           = join(".", slice(split(".", local.routes[0].host), 1, length(split(".", local.routes[0].host))))
}

module "edge" {
  source   = "../../../modules/compose-guest"
  for_each = local.edges

  manage         = local.manage
  guest_kind     = "lxc"
  guest_template = local.guest_template
  vmid           = each.value.vmid
  name           = each.value.hostname
  node           = each.key == "edge-b" ? "pve-003" : local.lab.entry_node
  bridge         = local.lab.network.bridges.lan.name
  storage        = "local-lvm"
  disk_gb        = 16
  firewall_group = "edge"
  power          = "core"
  ipv4_address   = "${each.value.ipv4}/${local.prefix}"
  ipv4_gateway   = local.lab.network.lan_gateway
  dns_servers    = [local.lab.network.lan_gateway]
}

module "edge_firewall" {
  source = "../../../modules/pve-guest-firewall"

  manage = local.manage
  attach = local.attach
  guests = {
    for name, guest in local.edges : name => {
      node_name    = name == "edge-b" ? "pve-003" : local.lab.entry_node
      container_id = guest.vmid
      group        = "edge"
    }
  }
}

output "planned_guests" {
  value = { for key, guest in module.edge : key => guest.planned_guest }
}

output "planned_vip" {
  value = local.lab.compose_edge.vip
}

output "planned_caddyfile" {
  value = templatefile("${path.module}/../config/Caddyfile.tftpl", {
    routes             = local.routes
    apex               = local.apex
    public_gateway_vip = local.lab.compose_edge.k8s_public_gateway_vip
  })
}

output "planned_keepalived" {
  value = {
    for name, guest in local.edges : name => templatefile("${path.module}/../config/keepalived.conf.tftpl", {
      priority     = guest.priority
      unicast_src  = guest.ipv4
      unicast_peer = one([for other, peer in local.edges : peer.ipv4 if other != name])
      vip          = local.lab.compose_edge.vip
      prefix       = local.prefix
    })
  }
}

output "planned_attachments" {
  value = module.edge_firewall.planned_attachments
}

output "manage_pinned" {
  value = local.manage
}

output "attach_pinned" {
  value = local.attach
}

output "ci_mode" {
  value = {
    use_fixture      = var.use_fixture
    use_remote_state = var.use_remote_state
    requested_manage = var.manage
    requested_attach = var.attach_edge_group
  }
}

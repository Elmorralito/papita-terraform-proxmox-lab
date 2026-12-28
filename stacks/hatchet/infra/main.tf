/**
 * CT-HATCHET (P1c). Pins golden template 0.1.1, VMID, and LAN address.
 * Honour var.manage: fixture plans keep the default false (no API writes);
 * Terraformer apply passes the registry apply_manage.
 * Window 2 attaches the hatchet group and renders the rehearsal Compose and Caddy
 * configs (../config). The live DB/keyset move stays a later window.
 * K8s hatchet-lite remains the live engine.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab            = module.cluster_facts
  manage         = var.manage
  attach         = var.attach_hatchet_group
  guest          = local.lab.compose_hatchet
  guest_template = "truenas-nfs-media:vztmpl/papita-compose-guest-0.1.1.tar.zst"

  edge_routes = yamldecode(file("${path.module}/../../edge-gw/config/routes.yaml")).routes
  apex        = join(".", slice(split(".", local.edge_routes[0].host), 1, length(split(".", local.edge_routes[0].host))))
  hosts = {
    dashboard_host = "hatchet.${local.apex}"
    grpc_host      = "hatchet-grpc.${local.apex}"
  }
}

module "hatchet" {
  source = "../../../modules/compose-guest"

  manage         = local.manage
  guest_kind     = "lxc"
  guest_template = local.guest_template
  vmid           = local.guest.vmid
  name           = local.guest.hostname
  node           = local.lab.entry_node
  bridge         = local.lab.network.bridges.lan.name
  storage        = "local-lvm"
  disk_gb        = 32
  firewall_group = "hatchet"
  power          = "core"
  ipv4_address   = "${local.guest.ipv4}/${local.guest.prefix}"
  ipv4_gateway   = local.lab.network.lan_gateway
  dns_servers    = [local.lab.network.lan_gateway]
}

module "hatchet_firewall" {
  source = "../../../modules/pve-guest-firewall"

  manage = local.manage
  attach = local.attach
  guests = {
    hatchet = {
      node_name    = local.lab.entry_node
      container_id = local.guest.vmid
      group        = "hatchet"
    }
  }
}

output "planned_guest" {
  value = module.hatchet.planned_guest
}

output "planned_attachments" {
  value = module.hatchet_firewall.planned_attachments
}

output "planned_hosts" {
  value = local.hosts
}

output "planned_compose" {
  value = templatefile("${path.module}/../config/compose.yaml.tftpl", local.hosts)
}

output "planned_compose_prod" {
  value = templatefile("${path.module}/../config/compose.prod.yaml.tftpl", local.hosts)
}

output "planned_caddyfile" {
  value = templatefile("${path.module}/../config/Caddyfile.tftpl", local.hosts)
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
    requested_attach = var.attach_hatchet_group
  }
}

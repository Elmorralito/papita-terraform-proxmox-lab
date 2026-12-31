/**
 * Compose app guests. Reads connectors/compose.clients.registry.yaml and filters
 * on var.env (D6). Honour var.manage: fixture plans keep the default false (no API
 * writes); Terraformer apply passes the registry apply_manage. An entry with
 * manage: false stays a stub even when the stack manages.
 * Guests attach the app security group when var.attach_app_group is true.
 * Preprod is out of scope.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab      = module.cluster_facts
  registry = yamldecode(file("${path.module}/../../../connectors/compose.clients.registry.yaml"))
  entries = {
    for key, entry in try(local.registry.clients, {}) : key => entry
    if entry.env == var.env
  }
  manage = var.manage
  attach = var.attach_app_group
  prefix = split("/", local.lab.network.lan_cidr)[1]
  # Golden LXC templates live on the shared media export (content vztmpl).
  template_store = "truenas-nfs-media:vztmpl"
}

module "guest" {
  source   = "../../../modules/compose-guest"
  for_each = local.entries

  manage         = local.manage && each.value.manage
  guest_kind     = each.value.guest.kind
  guest_template = each.value.guest.kind == "lxc" ? "${local.template_store}/${each.value.guest.guest_template}.tar.zst" : null
  template_vmid  = each.value.guest.kind == "qemu" ? 9000 : null
  vmid           = each.value.guest.vmid
  name           = each.value.guest.hostname
  node           = each.value.guest.node
  bridge         = try(each.value.guest.bridge, local.lab.network.bridges.lan.name)
  mtu            = try(each.value.guest.bridge, local.lab.network.bridges.lan.name) != local.lab.network.bridges.lan.name ? 1450 : null
  storage        = "local-lvm"
  cores          = try(each.value.guest.cores, 2)
  memory_mb      = try(each.value.guest.memory_mb, 2048)
  disk_gb        = try(each.value.guest.disk_gb, 32)
  firewall_group = "app"
  protection     = try(each.value.guest.protection, false)
  power          = each.value.power
  ipv4_address   = "${each.value.guest.ipv4}/${try(each.value.guest.prefix, local.prefix)}"
  ipv4_gateway   = try(each.value.guest.gateway, local.lab.network.lan_gateway)
  dns_servers    = [local.lab.network.lan_gateway]
}

module "app_firewall" {
  source = "../../../modules/pve-guest-firewall"

  manage = local.manage
  attach = local.attach
  guests = {
    for key, entry in local.entries : key => {
      node_name    = entry.guest.node
      container_id = entry.guest.vmid
      group        = "app"
    } if entry.manage && entry.guest.kind == "lxc"
  }
}

output "planned_guests" {
  value = { for key, guest in module.guest : key => guest.planned_guest }
}

output "planned_attachments" {
  value = module.app_firewall.planned_attachments
}

output "registry_keys" {
  value = sort(keys(local.entries))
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
    requested_attach = var.attach_app_group
  }
}

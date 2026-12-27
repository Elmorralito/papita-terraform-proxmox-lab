/**
 * Compose app guests (H2 stub). Reads connectors/compose.clients.registry.yaml
 * and filters on var.env (D6). clients is empty until VMID/IP/node/template pin.
 * manage is pinned false: Terraformer apply sets TF_VAR_manage=true, and H2
 * must stay a no-op. P1 will honour var.manage after an approved plan.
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
  # Ignore var.manage and TF_VAR_manage until P1.
  manage = false
  prefix = split("/", local.lab.network.lan_cidr)[1]
}

module "guest" {
  source   = "../../../modules/compose-guest"
  for_each = local.entries

  manage         = local.manage
  guest_kind     = each.value.guest.kind
  guest_template = each.value.guest.kind == "lxc" ? each.value.guest.guest_template : null
  template_vmid  = each.value.guest.kind == "qemu" ? 9000 : null
  vmid           = each.value.guest.vmid
  name           = each.value.guest.hostname
  node           = each.value.guest.node
  bridge         = local.lab.network.bridges.lan.name
  firewall_group = "app"
  power          = each.value.power
  ipv4_address   = "${each.value.guest.ipv4}/${local.prefix}"
  ipv4_gateway   = local.lab.network.lan_gateway
  dns_servers    = [local.lab.network.lan_gateway]
}

output "planned_guests" {
  value = { for key, guest in module.guest : key => guest.planned_guest }
}

output "registry_keys" {
  value = sort(keys(local.entries))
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

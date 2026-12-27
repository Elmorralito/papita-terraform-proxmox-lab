/**
 * CT-HATCHET (P1c). Pins golden template 0.1.1, VMID, and LAN address.
 * Honour var.manage: fixture/PR plans keep the default false (no API writes);
 * Terraformer apply sets TF_VAR_manage=true only after apply_manage is enabled.
 * Guest SG attach stays gated by attach_stateful_group=false until a later apply.
 * Hatchet Lite, Caddy TLS, and the live DB/keyset move stay later windows.
 * K8s hatchet-lite remains the live engine.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab            = module.cluster_facts
  manage         = var.manage
  attach         = var.attach_stateful_group
  guest          = local.lab.compose_hatchet
  guest_template = "truenas-nfs-media:vztmpl/papita-compose-guest-0.1.1.tar.zst"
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
  firewall_group = "stateful"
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
      group        = "stateful"
    }
  }
}

output "planned_guest" {
  value = module.hatchet.planned_guest
}

output "planned_attachments" {
  value = module.hatchet_firewall.planned_attachments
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
    requested_attach = var.attach_stateful_group
  }
}

/**
 * Throwaway guest for the app-delivery spike (docs/research/compose-gitops-agent-spike.md).
 * Sandbox band only, node-local storage, destroyed after the spike.
 * T15 places the guest on the first non-entry HA member and enrolls restart-in-place
 * HA (`max_relocate=0`) so a node-loss drill does not take down the entry node.
 * manage=false (default) creates nothing. First spike uses the stock Debian 13 vztmpl.
 * Terraform sets nesting only: Proxmox allows keyctl changes solely for root@pam.
 * Enable keyctl on the throwaway guest after create, as a separate approved action.
 * lxc-guest ignores later keyctl drift so that root action does not plan a revert.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab        = module.cluster_facts
  guest_vmid = coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50))
  guest_name = "spike-compose-agents-${var.sandbox_pr}"
  # First HA member that is not the entry node, so a node-loss drill stays off live guests.
  drill_node = sort([for n in local.lab.ha.nodes : n if n != local.lab.entry_node])[0]
  # Sandbox addresses follow the runner stack's convention: third octet 20, host = VMID - 700,
  # derived from the LAN CIDR facts so no address is hardcoded here.
  guest_ipv4 = "${cidrhost(local.lab.network.lan_cidr, 20 * 256 + local.guest_vmid - 700)}/${split("/", local.lab.network.lan_cidr)[1]}"
}

module "spike_ct" {
  source = "../../../modules/lxc-guest"

  vmid            = local.guest_vmid
  name            = local.guest_name
  node            = local.drill_node
  bridge          = local.lab.network.bridges.lan.name
  storage         = "local-lvm"
  ha_enabled      = true
  ha_nodes        = [local.drill_node]
  max_relocate    = 0
  start_on_boot   = false
  manage          = var.manage
  ostemplate      = var.ostemplate
  cores           = var.cores
  memory_mb       = var.memory_mb
  disk_gb         = var.disk_gb
  nesting         = true
  keyctl          = false
  ssh_public_keys = var.ssh_public_keys
  ipv4_address    = local.guest_ipv4
  ipv4_gateway    = local.lab.network.lan_gateway
  dns_servers     = [local.lab.network.lan_gateway]
  firewall        = true
  tags            = ["papita", "spike", "compose-agents"]
  description     = "Throwaway spike guest for compose delivery agents. Destroy after the spike."
}

output "planned_guest" {
  value = module.spike_ct.planned_guest
}

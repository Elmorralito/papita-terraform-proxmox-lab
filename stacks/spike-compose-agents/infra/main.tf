/**
 * Throwaway guest for the app-delivery spike (docs/research/compose-gitops-agent-spike.md).
 * Sandbox band only, node-local storage, no HA, destroyed after the spike.
 * manage=false (default) creates nothing.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab        = module.cluster_facts
  guest_vmid = coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50))
  guest_name = "spike-compose-agents-${var.sandbox_pr}"
  # Sandbox addresses follow the runner stack's convention (VMID - 700 in the apps /16).
  guest_ipv4 = "172.16.20.${local.guest_vmid - 700}/16"
}

module "spike_ct" {
  source = "../../../modules/lxc-guest"

  vmid            = local.guest_vmid
  name            = local.guest_name
  node            = local.lab.entry_node
  bridge          = local.lab.network.bridges.lan.name
  storage         = "local-lvm"
  ha_enabled      = false
  start_on_boot   = false
  manage          = var.manage
  ostemplate      = var.ostemplate
  cores           = var.cores
  memory_mb       = var.memory_mb
  disk_gb         = var.disk_gb
  nesting         = true
  keyctl          = true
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

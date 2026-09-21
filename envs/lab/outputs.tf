# Spoke-facing contract — prefer spoke_contract; individual outputs kept for clarity.

output "spoke_contract" {
  description = "Primary remote-state payload for app/service repos."
  value       = module.cluster_facts.spoke_contract
}

output "cluster_name" {
  value = module.cluster_facts.cluster_name
}

output "entry_node" {
  value = module.cluster_facts.entry_node
}

output "nodes" {
  value = module.cluster_facts.nodes
}

output "network" {
  value = module.cluster_facts.network
}

output "storage_ids" {
  description = "Shared PVE storage IDs: main / media / logs."
  value       = module.cluster_facts.storage_ids
}

output "ha" {
  value = module.cluster_facts.ha
}

output "qdevice" {
  description = "External QDevice host (not TrueNAS)."
  value       = module.cluster_facts.qdevice
}

output "storage_local" {
  description = "Per-node local storage IDs (not shared)."
  value       = module.cluster_facts.storage_local
}

output "truenas" {
  value = module.cluster_facts.truenas
}

output "unmanaged_guests" {
  description = "Inventory only — not created or updated by this root."
  value       = module.cluster_facts.unmanaged_guests
}

output "vmid_bands" {
  value = module.cluster_facts.vmid_bands
}

output "meta" {
  value = module.cluster_facts.meta
}

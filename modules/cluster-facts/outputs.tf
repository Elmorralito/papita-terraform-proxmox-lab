output "cluster_name" {
  description = "Proxmox cluster name."
  value       = local.cluster_name
}

output "entry_node" {
  description = "Preferred entry / deploy target node."
  value       = local.entry_node
}

output "nodes" {
  description = "Map of node name → ring0 address and role."
  value       = local.nodes
}

output "network" {
  description = "LAN/WAN/Tailscale CIDRs and bridge names."
  value       = local.network
}

output "qdevice" {
  description = "External QDevice host (not TrueNAS)."
  value       = local.qdevice
}

output "truenas" {
  description = "TrueNAS host, pool, NFS exports → PVE storage IDs."
  value       = local.truenas
}

output "storage_local" {
  description = "Per-node local storage IDs (not shared)."
  value       = local.storage_local
}

output "storage_ids" {
  description = "Convenience map of shared PVE storage IDs from TrueNAS NFS."
  value = {
    for k, v in local.truenas.nfs_exports : k => v.pve_storage_id
  }
}

output "ha" {
  description = "HA group name, node order, auto-enroll flag, shared-disk storage."
  value       = local.ha
}

output "placement_nodes" {
  description = "Nodes that currently host live guests. Separate from HA membership."
  value       = local.placement_nodes
}

output "unmanaged_guests" {
  description = "Existing guests tracked as inventory only (MVP does not manage them)."
  value       = local.unmanaged_guests
}

output "vmid_bands" {
  description = "Recommended VMID ranges for infra vs app spokes."
  value       = local.vmid_bands
}

output "k8s" {
  description = "Planned Kubernetes HA topology (IPs, VMIDs, ops blockers). Additive to spoke_contract."
  value       = local.k8s
}

output "compose_edge" {
  description = "Compose edge-gw VIP, prefix, CT-EDGE-A/B addresses, and Envoy public gateway LAN VIP."
  value       = local.compose_edge
}

output "compose_hatchet" {
  description = "Compose CT-HATCHET hostname, VMID, prefix, and LAN address."
  value       = local.compose_hatchet
}

output "meta" {
  description = "Provenance: architecture source, verify date, reconcile flag."
  value       = local.meta
}

output "spoke_contract" {
  description = "Stable bundle spokes should prefer via remote state (contract v1)."
  value = {
    contract_version = "1"
    cluster_name     = local.cluster_name
    entry_node       = local.entry_node
    nodes            = local.nodes
    network          = local.network
    storage_ids      = { for k, v in local.truenas.nfs_exports : k => v.pve_storage_id }
    storage_local    = local.storage_local
    qdevice          = local.qdevice
    ha_group         = local.ha.group_name # legacy label; PVE 9+ uses ha_nodes + HA rules
    ha_nodes         = local.ha.nodes
    ha_disk_storage  = local.ha.shared_disk_storage_id
    default_bridge   = local.network.bridges.lan.name
    vmid_bands       = local.vmid_bands
    k8s              = local.k8s
    compose_edge     = local.compose_edge
    compose_hatchet  = local.compose_hatchet
    # infra 100–199 remains reserved by convention (OPA policy also guards 100/101); CT 232 is tracked in unmanaged_guests.
    live_reconciled = var.live_reconciled
    last_verified   = var.last_verified
  }
}

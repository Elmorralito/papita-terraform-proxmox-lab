output "adopted" {
  description = "Whether this stack is declaring live TrueNAS objects."
  value       = var.adopt
}

output "child_datasets" {
  description = "Imported child dataset names."
  value       = var.adopt ? { for k, ds in truenas_dataset.child : k => ds.name } : {}
}

output "nfs_share_ids" {
  description = "Imported NFS share IDs keyed by role."
  value       = var.adopt ? { for k, share in truenas_nfs_share.share : k => share.id } : {}
}

output "unmanaged" {
  description = "TrueNAS and PVE surfaces this stack deliberately does not own."
  value = [
    "pools (data sources only: core-components, main_data_storage, usb_snapshots)",
    "pool root datasets",
    "apps scrutiny and tailscale",
    "disks and USB topology",
    "periodic snapshot tasks (none live after the 2026-12-22 recreate)",
    "replication from main_data_storage to usb_snapshots",
    "PVE NFS storage IDs",
  ]
}

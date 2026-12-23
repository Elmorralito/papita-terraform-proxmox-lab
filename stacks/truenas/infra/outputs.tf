output "adopted" {
  description = "Whether this stack is declaring live TrueNAS objects."
  value       = var.adopt
}

output "child_datasets" {
  description = "Imported child dataset names on main_data_storage."
  value       = var.adopt ? { for k, ds in truenas_dataset.child : k => ds.name } : {}
}

output "usb_datasets" {
  description = "USB destination dataset names for ISO, CT templates, OCI images, and logs."
  value       = var.adopt ? { for k, ds in truenas_dataset.usb_child : k => ds.name } : {}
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
    "k8s-csi replication onto usb_snapshots",
    "ISO directory split from ct-templates onto usb_snapshots/iso",
    "NFS path cutover and PVE NFS storage IDs",
  ]
}

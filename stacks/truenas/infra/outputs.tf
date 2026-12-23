output "adopted" {
  description = "Whether this stack is declaring live TrueNAS objects."
  value       = var.adopt
}

output "child_datasets" {
  description = "Imported child dataset names on main_data_storage."
  value       = var.adopt ? { for k, ds in truenas_dataset.child : k => ds.name } : {}
}

output "usb_datasets" {
  description = "USB dataset names for ISO, CT templates, OCI images, and snapshot replicas."
  value       = var.adopt ? { for k, ds in truenas_dataset.usb_child : k => ds.name } : {}
}

output "nfs_share_ids" {
  description = "Imported NFS share IDs keyed by role."
  value       = var.adopt ? { for k, share in truenas_nfs_share.share : k => share.id } : {}
}

output "usb_nfs_share_ids" {
  description = "NFS share IDs for the USB CT template, OCI image, and ISO datasets."
  value       = var.adopt ? { for k, share in truenas_nfs_share.usb : k => share.id } : {}
}

output "usb_replication_task_ids" {
  description = "Local snapshot replication task IDs onto usb_snapshots."
  value       = var.adopt ? { for k, task in truenas_replication_task.usb : k => task.id } : {}
}

output "pve_dataset" {
  description = "Dedicated guest-disk dataset on main_data_storage."
  value       = var.adopt ? truenas_dataset.pve[0].name : null
}

output "pve_nfs_share_id" {
  description = "NFS share ID for main_data_storage/pve."
  value       = var.adopt ? truenas_nfs_share.pve[0].id : null
}

output "unmanaged" {
  description = "TrueNAS and PVE surfaces this stack deliberately does not own."
  value = [
    "pools (data sources only: core-components, main_data_storage, usb_snapshots)",
    "pool root datasets",
    "apps scrutiny and tailscale",
    "disks and USB topology",
    "k8s-csi (left on main_data_storage; Kubernetes decommission)",
    "retirement of leftover main_data_storage CT/OCI datasets after PVE remount",
    "PVE NFS storage IDs and remount onto USB exports",
    "guest disk moves onto main_data_storage/pve and retirement of the pool root export",
  ]
}

variable "adopt" {
  type        = bool
  description = "When true, declare and import live TrueNAS datasets, NFS shares, scrub tasks, USB ISO/CT/OCI datasets, USB snapshot-replica datasets, local snapshot replication tasks, USB NFS shares 9-11, main_data_storage/pve, the ISO split cron job, host NFS ACLs, and periodic snapshot tasks. Default false keeps validate/plan offline."
  default     = false
}

variable "truenas_endpoint" {
  type        = string
  description = "TrueNAS WebSocket endpoint, for example wss://nas.example.internal/api/current. Empty uses a documentation placeholder so validate does not call the NAS."
  default     = null
}

variable "truenas_api_key" {
  type        = string
  description = "TrueNAS API key. Prefer TRUENAS_API_KEY in the environment. Never commit this value."
  sensitive   = true
  default     = null
}

variable "truenas_insecure" {
  type        = bool
  description = "Skip TLS verify. Use only for a trusted-LAN self-signed NAS certificate."
  default     = true
}

variable "nfs_hosts" {
  type        = list(string)
  description = "PVE node IPs allowed to mount lab NFS shares. Pass the live addresses at plan time; the default is a documentation range so this file stays free of lab addresses."
  default     = ["192.0.2.11", "192.0.2.12", "192.0.2.13", "192.0.2.14", "192.0.2.15"]

  validation {
    condition     = length(var.nfs_hosts) > 0
    error_message = "nfs_hosts must list at least one PVE client; an empty hosts list with empty networks opens the share."
  }
}

variable "nfs_direct_hosts" {
  type        = list(string)
  description = "Guest IPs that mount NFS directly, currently the K8s workers that reach k8s-csi through the pool root export. Added only to that root share."
  default     = ["192.0.2.31", "192.0.2.32"]

  validation {
    condition     = length(var.nfs_direct_hosts) > 0
    error_message = "nfs_direct_hosts must list the K8s workers that mount k8s-csi through the pool root export."
  }
}

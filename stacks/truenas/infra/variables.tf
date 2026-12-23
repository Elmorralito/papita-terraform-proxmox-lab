variable "adopt" {
  type        = bool
  description = "When true, declare and import live TrueNAS datasets, NFS shares, and scrub tasks, and create usb_snapshots datasets for iso, ct-templates, oci-images, and logs. Default false keeps validate/plan offline."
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

variable "nfs_networks" {
  type        = list(string)
  description = "NFS allow-list currently on the live shares. Pass the live CIDR at plan time; the default is a documentation range so this file stays free of lab addresses."
  default     = ["192.0.2.0/24"]
}

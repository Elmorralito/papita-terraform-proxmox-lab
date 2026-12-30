variable "use_fixture" {
  type        = bool
  description = "Offline fixture plan toggle (required by reusable-iac)."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Remote state toggle (required by reusable-iac)."
  default     = false
}

variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "manage" {
  type        = bool
  description = "When true, create VM 265 (piggies-db) on Proxmox. Fixture plans stay false."
  default     = false
}

variable "clone_vmid" {
  type        = number
  description = "Proxmox QEMU cloud-init template VMID (default 9000 debian-13-genericcloud on pve-001)."
  default     = 9000
}

variable "attach_piggies_db_group" {
  type        = bool
  description = "When true with manage, attach the piggies-db PVE firewall security group to VM 265."
  default     = true
}

variable "node" {
  type        = string
  description = "Primary Proxmox node for VM 265 (co-located with CT 264 piggies-prod on pve-002)."
  default     = "pve-002"
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN CIDR for VM 265 (piggies-db)."
  default     = "172.16.20.65/16"
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type    = number
  default = 8192
}

variable "disk_gb" {
  type    = number
  default = 64
}

variable "user_data_file_id" {
  type        = string
  description = "Optional cloud-init snippet volume id on truenas-nfs-media."
  default     = null
}

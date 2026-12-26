variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "manage" {
  type        = bool
  description = "When true, create the spike LXC on Proxmox (requires ostemplate and an approved plan)."
  default     = false
}

variable "sandbox_pr" {
  type        = number
  description = "Sandbox number; selects VMID 850-899 and a sandbox IP. Default 1 is the H1 throwaway guest."
  default     = 1

  validation {
    condition     = var.sandbox_pr > 0
    error_message = "sandbox_pr must be a positive number."
  }
}

variable "sandbox_vmid" {
  type        = number
  description = "Optional explicit sandbox VMID (850-899)."
  default     = null
  nullable    = true

  validation {
    condition     = var.sandbox_vmid == null ? true : (var.sandbox_vmid >= 850 && var.sandbox_vmid <= 899)
    error_message = "sandbox_vmid must be null or in band 850-899."
  }
}

variable "ostemplate" {
  type        = string
  description = "LXC template volume id. Default is the stock Debian 13 vztmpl used for the first spike; pin the golden template later."
  default     = "truenas-nfs-media:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Public keys for root on the spike CT."
  default     = []
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type    = number
  default = 2048
}

variable "disk_gb" {
  type    = number
  default = 16
}

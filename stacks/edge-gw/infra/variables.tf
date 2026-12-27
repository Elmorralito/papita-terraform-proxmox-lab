variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "use_fixture" {
  type        = bool
  description = "Accepted for Terraformer spoke plans; this stack reads cluster-facts locally."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Accepted for Terraformer spoke plans; unused while manage stays pinned false."
  default     = false
}

variable "manage" {
  type        = bool
  description = "Ignored while P1 pins create off. A later approved plan will honour manage."
  default     = false
}

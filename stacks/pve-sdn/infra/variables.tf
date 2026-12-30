variable "proxmox_endpoint" {
  type        = string
  description = "Proxmox VE API endpoint URL (set via TF_VAR_proxmox_endpoint in CI)."
  default     = null
}

variable "use_fixture" {
  type        = bool
  description = "Accepted for Terraformer spoke plans; this stack reads cluster-facts locally."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Accepted for Terraformer spoke plans; this stack reads cluster-facts locally."
  default     = false
}

variable "manage" {
  type        = bool
  description = "When true, create/update Proxmox SDN EVPN resources. Default false keeps PR plans offline."
  default     = false
}

variable "enable_canary_vnet" {
  type        = bool
  description = "When true, include vntest (10.20.99.0/24) for Phase 1 cross-node VXLAN/MTU validation."
  default     = false
}

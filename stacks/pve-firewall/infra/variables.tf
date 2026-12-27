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
  description = "Accepted for Terraformer spoke plans; live apply uses remote state."
  default     = false
}

variable "manage" {
  type        = bool
  description = "When true, create the five cluster security groups and attach them to nothing. Default false keeps fixture plans offline."
  default     = false
}

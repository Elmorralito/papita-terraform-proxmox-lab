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
  description = "When true, manage CT-HATCHET from golden template 0.1.1. Default false keeps fixture plans offline."
  default     = false
}

variable "attach_stateful_group" {
  type        = bool
  description = "When true with manage, attach the stateful security group to CT-HATCHET. Default false keeps create and attach in separate windows."
  default     = false
}

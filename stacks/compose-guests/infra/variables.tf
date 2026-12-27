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
  description = "Accepted for Terraformer spoke plans; unused while the stack stays a stub."
  default     = false
}

variable "manage" {
  type        = bool
  description = "Honoured only after P1. H2 pins create off so Terraformer apply cannot create guests."
  default     = false
}

variable "env" {
  type        = string
  description = "Registry env filter (D6). Preprod is out of scope."
  default     = "prod"

  validation {
    condition     = contains(["lab", "staging", "prod"], var.env)
    error_message = "env must be lab, staging or prod."
  }
}

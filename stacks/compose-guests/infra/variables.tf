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
  description = "Accepted for Terraformer spoke plans; this stack reads cluster-facts locally."
  default     = false
}

variable "manage" {
  type        = bool
  description = "When true, create the registry guests whose entry has manage: true. Fixture plans keep false; Terraformer apply passes the registry apply_manage."
  default     = false
}

variable "attach_app_group" {
  type        = bool
  description = "When true with manage, attach the app security group to each managed LXC guest. Set false only to detach."
  default     = true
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

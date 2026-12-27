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
  description = "When true, manage CT-EDGE-A/B from golden template 0.1.1. Default false keeps fixture plans offline."
  default     = false
}

variable "attach_edge_group" {
  type        = bool
  description = "When true with manage, attach the edge security group to CT 260/261. Default true keeps the live attach. Set false only to detach."
  default     = true
}

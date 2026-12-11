variable "manage" {
  type        = bool
  description = "When true, create worker VMs and PVE 9 HA resources."
  default     = false
}

variable "template_vm_id" {
  type     = number
  default  = null
  nullable = true
}

variable "template_node" {
  type        = string
  description = "Proxmox node that holds the template VM config (required for cross-node clone)."
  default     = "pve-001"
}

variable "snippet_upload_node" {
  type        = string
  description = "Node used only to upload shared NFS snippets."
  default     = "pve-001"
}

variable "vm_datastore" {
  type = string
}

variable "snippet_datastore" {
  type     = string
  default  = null
  nullable = true
}

variable "bridge" {
  type    = string
  default = "vmbr0"
}

variable "node_gateway" {
  type = string
}

variable "node_cidr" {
  type    = number
  default = 16
}

variable "dns_servers" {
  type = list(string)
}

variable "dns_domain" {
  type = string
}

variable "api_vip" {
  type        = string
  description = "Kubernetes API VIP for /etc/hosts (controlPlaneEndpoint DNS)."
}

variable "api_dns_name" {
  type        = string
  description = "API DNS name written into guest /etc/hosts."
}

variable "ssh_public_key" {
  type    = string
  default = ""
}

variable "kubernetes_version" {
  type    = string
  default = "v1.32.0"
}

variable "kubernetes_apt_minor" {
  type    = string
  default = "v1.32"
}

variable "ha_nodes" {
  type = list(string)
}

variable "max_relocate" {
  type        = number
  description = "Proxmox HA max_relocate for worker VMs (0 prevents relocating a 20 GiB worker onto a host already running another 20 GiB worker)."
  default     = 3

  validation {
    condition     = var.max_relocate >= 0 && floor(var.max_relocate) == var.max_relocate
    error_message = "max_relocate must be a non-negative integer."
  }
}

variable "workers" {
  type = map(object({
    pve_node  = string
    vm_id     = number
    ip        = string
    cpu_cores = optional(number, 4)
    memory_mb = optional(number, 8192)
  }))

  validation {
    condition     = length(var.workers) >= 1
    error_message = "Define at least one worker VM (scale via map keys)."
  }
}

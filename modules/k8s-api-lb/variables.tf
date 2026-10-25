variable "manage" {
  type        = bool
  description = "When true, create LB VMs, snippets, and PVE 9 HA resources. Default stub for CI."
  default     = false
}

variable "template_vm_id" {
  type        = number
  description = "Cloud-init Linux template VMID (required when manage=true)."
  default     = null
  nullable    = true
}

variable "template_node" {
  type        = string
  description = "Proxmox node that holds the template VM config (required for cross-node clone)."
  default     = "pve-001"
}

variable "snippet_upload_node" {
  type        = string
  description = "Node used only to upload shared NFS snippets (any cluster member with the store mounted)."
  default     = "pve-001"
}

variable "vm_datastore" {
  type        = string
  description = "Shared datastore for cloned VM disks (HA-capable)."
}

variable "snippet_datastore" {
  type        = string
  description = "Shared datastore with content type snippets (required when manage=true)."
  default     = null
  nullable    = true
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

variable "ssh_public_key" {
  type        = string
  description = "Injected into k8sadmin. Required when manage=true."
  default     = ""
}

variable "api_vip" {
  type = string
}

variable "network_interface" {
  type        = string
  description = "Guest NIC name for Keepalived VIP (Ubuntu cloud images use eth0)."
  default     = "eth0"
}

variable "ha_nodes" {
  type        = list(string)
  description = "PVE nodes for HA node-affinity (PVE 9+)."
}

variable "control_plane_nodes" {
  type = list(object({
    name = string
    ip   = string
  }))

  validation {
    condition     = length(var.control_plane_nodes) >= 3
    error_message = "Provide at least three control-plane API backends for HA."
  }
}

variable "load_balancers" {
  type = map(object({
    pve_node  = string
    vm_id     = number
    ip        = string
    priority  = number
    cpu_cores = optional(number, 2)
    memory_mb = optional(number, 2048)
  }))

  validation {
    condition     = contains([0, 2], length(var.load_balancers))
    error_message = "load_balancers must be empty (kube-vip) or exactly two HAProxy/Keepalived VMs."
  }
}

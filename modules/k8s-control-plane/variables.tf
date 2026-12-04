variable "manage" {
  type        = bool
  description = "When true, create control-plane VMs and PVE 9 HA resources."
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

variable "ssh_public_key" {
  type    = string
  default = ""
}

variable "api_vip" {
  type = string
}

variable "api_dns_name" {
  type = string
}

variable "api_port" {
  type    = number
  default = 6443
}

variable "kubernetes_version" {
  type        = string
  description = "Pinned Kubernetes version for kubeadm config, e.g. v1.32.0."
  default     = "v1.32.0"
}

variable "kubernetes_apt_minor" {
  type        = string
  description = "pkgs.k8s.io minor stream, e.g. v1.32."
  default     = "v1.32"
}

variable "pod_subnet" {
  type    = string
  default = "10.244.0.0/16"
}

variable "service_subnet" {
  type    = string
  default = "10.96.0.0/12"
}
variable "ha_nodes" {
  type = list(string)
}

variable "max_relocate" {
  type        = number
  description = "Proxmox HA max_relocate count (0 for node-local storage such as local-lvm, >0 for shared storage)."
  default     = 3
}

variable "control_planes" {
  type = map(object({
    pve_node  = string
    vm_id     = number
    ip        = string
    cpu_cores = optional(number, 4)
    memory_mb = optional(number, 8192)
  }))

  validation {
    condition     = contains([1, 3], length(var.control_planes))
    error_message = "One (single-CP) or three (stacked-etcd HA) control-plane VMs are required."
  }
}

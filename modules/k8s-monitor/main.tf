/**
 * k8s-monitor — Debian LXC for external Prometheus + Alertmanager
 * (Docker Compose under stacks/k8s-monitor/addons/; Grafana on QDevice 172.16.0.99).
 */

variable "vmid" {
  type = number
  validation {
    condition     = var.vmid >= 200 && var.vmid <= 899
    error_message = "vmid must be in apps band 200–899."
  }
  default = 231
}

variable "name" {
  type    = string
  default = "k8s-monitor"
}

variable "node" {
  type = string
}

variable "bridge" {
  type = string
}

variable "storage" {
  type        = string
  description = "HA-capable shared storage for rootfs (truenas-nfs-main)."
}

variable "ha_nodes" {
  type        = list(string)
  description = "PVE nodes for HA node-affinity (PVE 9+; replaces legacy ha_group)."

  validation {
    condition     = length(var.ha_nodes) > 0
    error_message = "ha_nodes must list at least one cluster node."
  }
}

variable "lan_gateway" {
  type = string
}

variable "lan_cidr" {
  type        = string
  description = "Used to validate ipv4_address is inside the lab LAN."
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN address as CIDR (host bits + mask matching lan)."
  default     = "172.16.20.11/16"
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "manage" {
  type        = bool
  description = "When true, create the Proxmox Debian LXC (requires ostemplate)."
  default     = false
}

variable "ostemplate" {
  type        = string
  description = "LXC template volume id when manage=true (e.g. truenas-nfs-media:vztmpl/debian-13-standard_….tar.zst)."
  default     = null
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type    = number
  default = 8192
}

variable "disk_gb" {
  type    = number
  default = 64
}

variable "tags" {
  type = list(string)
  default = [
    "project-k8s-monitor",
    "role-observability",
    "env-lab",
  ]

  validation {
    condition = alltrue([
      for t in var.tags : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", t))
    ])
    error_message = "Each tag must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ (Proxmox rejects characters like '=')."
  }
}

variable "timeout_delete" {
  type    = number
  default = 300
}

check "lan_cidr_valid" {
  assert {
    condition     = can(cidrhost(var.lan_cidr, 0))
    error_message = "lan_cidr must be a valid IPv4 CIDR."
  }
}

module "guest" {
  source = "../lxc-guest"

  vmid           = var.vmid
  name           = var.name
  node           = var.node
  bridge         = var.bridge
  storage        = var.storage
  cores          = var.cores
  memory_mb      = var.memory_mb
  disk_gb        = var.disk_gb
  tags           = var.tags
  manage         = var.manage
  ostemplate     = var.ostemplate
  ipv4_address   = var.ipv4_address
  ipv4_gateway   = var.lan_gateway
  dns_servers    = var.dns_servers
  ha_enabled     = true
  ha_nodes       = var.ha_nodes
  nesting        = true
  unprivileged   = true
  firewall       = true
  timeout_delete = var.timeout_delete
  description    = "k8s-monitor: Prometheus + Grafana + Alertmanager (Docker Compose)"
}

output "planned_guest" {
  description = "Normalized LXC guest request (stub or live)."
  value       = module.guest.planned_guest
}

output "monitor" {
  description = "Stable identity + LAN endpoints for operators."
  value = {
    vmid         = var.vmid
    name         = var.name
    ipv4_address = var.ipv4_address
    # Grafana is on the QDevice Pi (outside this CT); Prometheus/Alertmanager stay here.
    grafana_url      = "http://172.16.0.99:3000"
    prometheus_url   = "http://${split("/", var.ipv4_address)[0]}:9090"
    alertmanager_url = "http://${split("/", var.ipv4_address)[0]}:9093"
    k8s_api_scrape   = "https://172.16.30.10:6443"
    bootstrap_addons = "stacks/k8s-monitor/addons/"
  }
}

output "vmid" {
  value = module.guest.vmid
}

output "name" {
  value = module.guest.name
}

output "vm_id" {
  value = module.guest.vm_id
}

output "ha_resource_id" {
  value = module.guest.ha_resource_id
}

output "ha_rule" {
  value = try(module.guest.planned_guest.ha_rule, null)
}

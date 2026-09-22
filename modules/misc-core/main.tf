/**
 * misc-core — lab “core” misc services.
 * Default asset: HA PostgreSQL LXC on LAN (2 CPU / 4 GiB / 128 GiB).
 */

variable "vmid" {
  type    = number
  default = 230
}

variable "name" {
  type    = string
  default = "misc-core-postgres"
}

variable "node" {
  type = string
}

variable "bridge" {
  type = string
}

variable "storage" {
  type        = string
  description = "Must be HA-capable shared storage (truenas-nfs-main)."
}

variable "ha_group" {
  type = string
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
  default     = "172.16.20.10/16"
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "manage" {
  type    = bool
  default = false
}

variable "ostemplate" {
  type    = string
  default = null
}

variable "tags" {
  type = list(string)
  # Proxmox rejects '=' and other specials; keep alphanumeric / . _ -
  default = [
    "project-misc-core",
    "role-postgres",
    "env-lab",
  ]

  validation {
    condition = alltrue([
      for t in var.tags : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", t))
    ])
    error_message = "Each tag must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ (Proxmox rejects characters like '=')."
  }
}

variable "postgres_port" {
  type    = number
  default = 5432
}

locals {
  lan_prefix_len = split("/", var.lan_cidr)[1]
  guest_host     = cidrhost(var.ipv4_address, 0)
  # Network address of guest when masked with LAN prefix must equal LAN network.
  guest_network = cidrhost("${local.guest_host}/${local.lan_prefix_len}", 0)
  lan_network   = cidrhost(var.lan_cidr, 0)
}

check "guest_ip_in_lan_cidr" {
  assert {
    condition     = local.guest_network == local.lan_network
    error_message = "ipv4_address host must be inside lan_cidr."
  }
}

module "postgres_lxc" {
  source = "../lxc-guest"

  vmid         = var.vmid
  name         = var.name
  node         = var.node
  bridge       = var.bridge
  storage      = var.storage
  cores        = 2
  memory_mb    = 4096
  disk_gb      = 128
  tags         = var.tags
  manage       = var.manage
  ostemplate   = var.ostemplate
  os_type      = "debian"
  ipv4_address = var.ipv4_address
  ipv4_gateway = var.lan_gateway
  dns_servers  = var.dns_servers
  ha_enabled   = true
  ha_group     = var.ha_group
  firewall     = true
  description  = "misc-core PostgreSQL LXC (HA, LAN-only intent)"
}

locals {
  postgres = {
    role               = "postgresql"
    listen_intent      = "bind LAN only (do not expose WAN)"
    port               = var.postgres_port
    bootstrap          = "After CT is up: apt update && apt install -y postgresql; set listen_addresses to LAN IP; restrict pg_hba to lan_cidr."
    egress_enforcement = "NIC firewall flag on; WAN deny-except-updates must be implemented on pfSense (VMID 100) / edge FW — see examples/misc-core README."
  }
}

output "planned_guest" {
  value = module.postgres_lxc.planned_guest
}

output "postgres" {
  description = "PostgreSQL intent (install is post-create; not done by Terraform)."
  value       = local.postgres
}

output "vmid" {
  value = module.postgres_lxc.vmid
}

output "name" {
  value = module.postgres_lxc.name
}

output "vm_id" {
  value = module.postgres_lxc.vm_id
}

output "ha_resource_id" {
  value = module.postgres_lxc.ha_resource_id
}

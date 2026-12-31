# Thin Compose guest profile over lxc-guest or qemu-guest.
# Pins the golden template, restart-in-place HA, nesting, and a power tag.
# Terraform sets nesting only: Proxmox allows keyctl changes solely for root@pam.
# Enable keyctl after create as a separate approved root action.
# lxc-guest ignores later keyctl drift so that root action does not plan a revert.
# Stub by default (manage=false). No provisioners: bootstrap lives in the golden template.
# operating_system stays tracked on lxc-guest; ignore_changes on that block is rejected.

variable "manage" {
  type        = bool
  description = "When true, create the guest through the inner module."
  default     = false
}

variable "guest_kind" {
  type        = string
  description = "lxc for CT-SMM and LXC services; qemu for PIGGIES_PROD."
  default     = "lxc"

  validation {
    condition     = contains(["lxc", "qemu"], var.guest_kind)
    error_message = "guest_kind must be lxc or qemu."
  }
}

variable "guest_template" {
  type        = string
  description = "Pinned golden template: LXC vztmpl volume id, or unused when qemu uses template_vmid."
  default     = null
  nullable    = true
}

variable "template_vmid" {
  type        = number
  description = "QEMU clone source VMID when guest_kind=qemu and manage=true."
  default     = null
  nullable    = true
}

variable "vmid" {
  type = number
}

variable "name" {
  type = string
}

variable "node" {
  type = string
}

variable "bridge" {
  type = string
}

variable "storage" {
  type        = string
  description = "Node-local storage for Compose guests (local-lvm)."
  default     = "local-lvm"
}

variable "firewall_group" {
  type        = string
  description = "PVE firewall security group attached in P1 (edge, app, stateful, hatchet, runner, monitor)."

  validation {
    condition     = contains(["edge", "app", "stateful", "hatchet", "runner", "monitor"], var.firewall_group)
    error_message = "firewall_group must be edge, app, stateful, hatchet, runner or monitor."
  }
}

variable "power" {
  type        = string
  description = "Power class tag: core, daytime or on-demand."
  default     = "daytime"

  validation {
    condition     = contains(["core", "daytime", "on-demand"], var.power)
    error_message = "power must be core, daytime or on-demand."
  }
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type    = number
  default = 2048
}

variable "disk_gb" {
  type    = number
  default = 32
}

variable "mtu" {
  type        = number
  description = "Optional network interface MTU for LXC guests (e.g. 1450 for VXLAN EVPN VNets)."
  default     = null
}

variable "ipv4_address" {
  type    = string
  default = "dhcp"
}

variable "ipv4_gateway" {
  type    = string
  default = null
}

variable "dns_servers" {
  type    = list(string)
  default = ["192.0.2.1"]
}

variable "ssh_public_keys" {
  type    = list(string)
  default = []
}

variable "ha_nodes" {
  type    = list(string)
  default = null
}

variable "tags" {
  type    = list(string)
  default = []
}

variable "protection" {
  type        = bool
  description = "Enable Proxmox delete/destroy protection on the guest."
  default     = false
}

locals {
  is_lxc = var.guest_kind == "lxc"
  guest_tags = distinct(concat(var.tags, [
    "compose",
    "power-${var.power}",
    "fw-${var.firewall_group}",
  ]))
}

check "template_required_when_manage_lxc" {
  assert {
    condition     = !var.manage || !local.is_lxc || var.guest_template != null
    error_message = "manage=true for an LXC Compose guest requires guest_template."
  }
}

check "template_vmid_required_when_manage_qemu" {
  assert {
    condition     = !var.manage || local.is_lxc || var.template_vmid != null
    error_message = "manage=true for a QEMU Compose guest requires template_vmid."
  }
}

module "lxc" {
  source = "../lxc-guest"
  count  = local.is_lxc ? 1 : 0

  vmid            = var.vmid
  name            = var.name
  node            = var.node
  bridge          = var.bridge
  mtu             = var.mtu
  storage         = var.storage
  cores           = var.cores
  memory_mb       = var.memory_mb
  disk_gb         = var.disk_gb
  manage          = var.manage
  ostemplate      = var.guest_template
  nesting         = true
  keyctl          = false
  ssh_public_keys = var.ssh_public_keys
  ipv4_address    = var.ipv4_address
  ipv4_gateway    = var.ipv4_gateway
  dns_servers     = var.dns_servers
  firewall        = true
  protection      = var.protection
  ha_enabled      = true
  ha_nodes        = coalesce(var.ha_nodes, [var.node])
  max_restart     = 10
  max_relocate    = 0
  tags            = local.guest_tags
  description     = "Compose guest (${var.firewall_group}, power=${var.power})."
}

module "qemu" {
  source = "../qemu-guest"
  count  = local.is_lxc ? 0 : 1

  vmid         = var.vmid
  name         = var.name
  node         = var.node
  bridge       = var.bridge
  storage      = var.storage
  cores        = var.cores
  memory_mb    = var.memory_mb
  disk_gb      = var.disk_gb
  manage       = var.manage
  clone_vmid   = var.template_vmid
  ipv4_address = var.ipv4_address
  ipv4_gateway = var.ipv4_gateway
  dns_servers  = var.dns_servers
  protection   = var.protection
  ha_enabled   = true
  ha_nodes     = coalesce(var.ha_nodes, [var.node])
  max_restart  = 10
  max_relocate = 0
  tags         = local.guest_tags
  description  = "Compose guest (${var.firewall_group}, power=${var.power})."
}

output "planned_guest" {
  description = "Inner module plan for this Compose guest."
  value       = local.is_lxc ? module.lxc[0].planned_guest : module.qemu[0].planned_guest
}

output "guest_kind" {
  value = var.guest_kind
}

output "firewall_group" {
  value = var.firewall_group
}

output "power" {
  value = var.power
}

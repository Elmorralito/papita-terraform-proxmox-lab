# Declarative Proxmox VE SDN EVPN (VXLAN + FRR BGP-EVPN) module.
# manage=false (default): exposes planned_sdn only, zero Proxmox API calls.
# manage=true: creates EVPN controller, EVPN zone, VNets, subnets, and triggers
# cluster-wide SDN apply. Designed for unmanaged L2 switches (MTU 1450, UDP 4789).

variable "manage" {
  type        = bool
  description = "When true, manage Proxmox VE SDN resources via API. Default false keeps PR plans offline."
  default     = false
}

variable "controller_id" {
  type        = string
  description = "Proxmox SDN EVPN controller ID (1-8 lowercase alphanumeric chars)."
  default     = "evpnlab"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.controller_id))
    error_message = "controller_id must be 2-8 lowercase alphanumeric characters starting with a letter."
  }
}

variable "asn" {
  type        = number
  description = "Private BGP ASN for the EVPN controller (64512-65534)."
  default     = 65000

  validation {
    condition     = var.asn >= 64512 && var.asn <= 65534
    error_message = "asn must be in the private 16-bit ASN range (64512-65534)."
  }
}

variable "peers" {
  type        = list(string)
  description = "PVE cluster node underlay IPv4 addresses for BGP-EVPN peering."

  validation {
    condition     = length(var.peers) >= 2
    error_message = "EVPN requires at least 2 cluster peer IP addresses."
  }
}

variable "zone_id" {
  type        = string
  description = "Proxmox SDN EVPN zone ID (2-8 lowercase alphanumeric chars; Linux VRF name limit)."
  default     = "zpapita"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.zone_id))
    error_message = "zone_id must be 2-8 lowercase alphanumeric characters starting with a letter."
  }
}

variable "vrf_vxlan" {
  type        = number
  description = "L3 VRF VXLAN VNI tag for the EVPN zone."
  default     = 10000

  validation {
    condition     = var.vrf_vxlan >= 1 && var.vrf_vxlan <= 16777215
    error_message = "vrf_vxlan must be a valid 24-bit VXLAN VNI (1-16777215)."
  }
}

variable "mtu" {
  type        = number
  description = "Overlay MTU (1450 accounts for 50-byte VXLAN overhead on 1500-byte Ethernet)."
  default     = 1450

  validation {
    condition     = var.mtu >= 1280 && var.mtu <= 1450
    error_message = "mtu must be between 1280 and 1450 for standard 1500-byte underlay links."
  }
}

variable "exit_nodes" {
  type        = list(string)
  description = "PVE node names acting as EVPN L3 exit nodes."
  default     = []
}

variable "primary_exit_node" {
  type        = string
  description = "Primary EVPN exit node (avoids asymmetric routing when multiple exit nodes exist)."
  default     = null
}

variable "exit_nodes_local_routing" {
  type        = bool
  description = "Enable local routing on EVPN exit nodes so hosts/underlay can reach overlay subnets."
  default     = true
}

variable "advertise_subnets" {
  type        = bool
  description = "Advertise VNet subnets in EVPN."
  default     = true
}

variable "vnets" {
  type = map(object({
    tag           = number
    alias         = optional(string, "")
    cidr          = string
    gateway       = string
    snat          = optional(bool, false)
    isolate_ports = optional(bool, false)
  }))
  description = "Map of VNet ID (2-8 lowercase alphanumeric chars) to VNI tag and L3 subnet settings."

  validation {
    condition = alltrue([
      for name in keys(var.vnets) : can(regex("^[a-z][a-z0-9]{1,7}$", name))
    ])
    error_message = "Each VNet name must be 2-8 lowercase alphanumeric chars starting with a letter."
  }

  validation {
    condition     = length(distinct([for v in values(var.vnets) : v.tag])) == length(var.vnets)
    error_message = "Every VNet must have a unique VXLAN VNI tag."
  }

  validation {
    condition = alltrue([
      for v in values(var.vnets) : v.tag != var.vrf_vxlan
    ])
    error_message = "VNet VNI tags must not collide with vrf_vxlan."
  }

  validation {
    condition = alltrue([
      for v in values(var.vnets) : v.alias == "" || can(regex("^[A-Za-z0-9 _().-]+$", v.alias))
    ])
    error_message = "VNet alias may only contain alphanumeric characters, spaces, hyphens, underscores, dots, and parentheses."
  }
}

locals {
  planned_sdn = {
    managed = var.manage
    phase   = var.manage ? "live" : "stub"
    controller = {
      id    = var.controller_id
      asn   = var.asn
      peers = sort(var.peers)
    }
    zone = {
      id                       = var.zone_id
      controller               = var.controller_id
      vrf_vxlan                = var.vrf_vxlan
      mtu                      = var.mtu
      exit_nodes               = sort(var.exit_nodes)
      primary_exit_node        = var.primary_exit_node
      exit_nodes_local_routing = var.exit_nodes_local_routing
      advertise_subnets        = var.advertise_subnets
    }
    vnets = var.vnets
  }
}

resource "proxmox_sdn_controller_evpn" "this" {
  count = var.manage ? 1 : 0

  id    = var.controller_id
  asn   = var.asn
  peers = toset(var.peers)
}

resource "proxmox_sdn_zone_evpn" "this" {
  count = var.manage ? 1 : 0

  id                       = var.zone_id
  controller               = proxmox_sdn_controller_evpn.this[0].id
  vrf_vxlan                = var.vrf_vxlan
  mtu                      = var.mtu
  exit_nodes               = length(var.exit_nodes) > 0 ? toset(var.exit_nodes) : null
  primary_exit_node        = var.primary_exit_node
  exit_nodes_local_routing = var.exit_nodes_local_routing
  advertise_subnets        = var.advertise_subnets
}

resource "proxmox_sdn_vnet" "vnet" {
  for_each = var.manage ? var.vnets : {}

  id            = each.key
  zone          = proxmox_sdn_zone_evpn.this[0].id
  tag           = each.value.tag
  alias         = each.value.alias != "" ? each.value.alias : null
  isolate_ports = each.value.isolate_ports
}

resource "proxmox_sdn_subnet" "subnet" {
  for_each = var.manage ? var.vnets : {}

  cidr    = each.value.cidr
  vnet    = proxmox_sdn_vnet.vnet[each.key].id
  gateway = each.value.gateway
  snat    = each.value.snat
}

resource "terraform_data" "sdn_config_digest" {
  count = var.manage ? 1 : 0

  input = sha256(jsonencode({
    controller = local.planned_sdn.controller
    zone       = local.planned_sdn.zone
    vnets      = local.planned_sdn.vnets
  }))
}

resource "proxmox_sdn_applier" "this" {
  count = var.manage ? 1 : 0

  on_create  = true
  on_destroy = true

  depends_on = [
    proxmox_sdn_controller_evpn.this,
    proxmox_sdn_zone_evpn.this,
    proxmox_sdn_vnet.vnet,
    proxmox_sdn_subnet.subnet,
  ]

  lifecycle {
    replace_triggered_by = [terraform_data.sdn_config_digest[0]]
  }
}

output "planned_sdn" {
  description = "Normalized SDN EVPN controller, zone, and VNet plan (stub or live)."
  value       = local.planned_sdn
}

output "vnet_ids" {
  description = "Sorted list of configured VNet IDs."
  value       = sort(keys(var.vnets))
}

output "managed_vnet_ids" {
  description = "VNet IDs created when manage=true; empty while stubbed."
  value       = sort(keys(proxmox_sdn_vnet.vnet))
}

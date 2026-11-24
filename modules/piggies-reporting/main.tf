/**
 * piggies-reporting — Standalone Debian 13 QEMU VM for Apache Superset BI
 * (Docker Compose under stacks/piggies-reporting/addons/; dynamic 6 GiB - 12 GiB virtio-balloon RAM).
 */

variable "vmid" {
  type = number
  validation {
    condition     = var.vmid >= 200 && var.vmid <= 899
    error_message = "vmid must be in apps band 200–899."
  }
  default = 235
}

variable "name" {
  type    = string
  default = "piggies-reporting"
}

variable "node" {
  type        = string
  description = "Preferred PVE node for VM placement (default pve-003 per cluster capacity audit)."
  default     = "pve-003"
}

variable "template_node" {
  type        = string
  description = "PVE node hosting template_vm_id (9000 lives on pve-001)."
  default     = "pve-001"
}

variable "template_vm_id" {
  type        = number
  description = "Cloud-init Debian 13 template VMID."
  default     = 9000
}

variable "snippet_datastore" {
  type        = string
  description = "Shared NFS datastore for cloud-init snippets."
  default     = "truenas-nfs-media"
}

variable "bridge" {
  type = string
}

variable "storage" {
  type        = string
  description = "HA-capable shared storage for VM disk (truenas-nfs-main)."
}

variable "ha_nodes" {
  type        = list(string)
  description = "PVE nodes for HA node-affinity (PVE 9+; prefers var.node first)."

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
  default     = "172.16.20.12/16"
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "manage" {
  type        = bool
  description = "When true, clone VMID 9000 and create the Proxmox QEMU VM."
  default     = false
}

variable "ssh_public_key" {
  type        = string
  description = "SSH public key injected into cloud-init (required when manage=true)."
  default     = ""
}

check "ssh_key_required_when_manage" {
  assert {
    condition     = !var.manage || trimspace(var.ssh_public_key) != ""
    error_message = "manage=true requires a non-empty ssh_public_key so debian can SSH after clone."
  }
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type        = number
  description = "Dedicated (scale-out ceiling) RAM in MiB (12 GiB default)."
  default     = 12288
}

variable "memory_min_mb" {
  type        = number
  description = "Guaranteed baseline floor (virtio-balloon floating) RAM in MiB (6 GiB default)."
  default     = 6144
}

variable "disk_gb" {
  type    = number
  default = 40
}

variable "superset_port" {
  type    = number
  default = 8088
}

variable "tags" {
  type = list(string)
  default = [
    "project-piggies-reporting",
    "role-bi-superset",
    "env-lab",
  ]

  validation {
    condition = alltrue([
      for t in var.tags : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", t))
    ])
    error_message = "Each tag must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ (Proxmox rejects characters like '=')."
  }
}

locals {
  ordered_ha_nodes = distinct(concat([var.node], var.ha_nodes))
  ip_only          = split("/", var.ipv4_address)[0]
}

check "lan_cidr_valid" {
  assert {
    condition     = can(cidrhost(var.lan_cidr, 0))
    error_message = "lan_cidr must be a valid IPv4 CIDR."
  }
}

resource "proxmox_virtual_environment_file" "cloud_init" {
  count = var.manage && trimspace(var.ssh_public_key) != "" ? 1 : 0

  content_type = "snippets"
  datastore_id = var.snippet_datastore
  node_name    = var.template_node
  file_mode    = "0700"

  source_raw {
    file_name = "${var.name}-cloud-init.yaml"
    data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
      hostname       = var.name
      ssh_public_key = trimspace(var.ssh_public_key)
    })
  }

  lifecycle {
    ignore_changes = [node_name]
  }
}

module "guest" {
  source = "../qemu-guest"

  vmid               = var.vmid
  name               = var.name
  node               = var.node
  bridge             = var.bridge
  storage            = var.storage
  cores              = var.cores
  memory_mb          = var.memory_mb
  floating_memory_mb = var.memory_min_mb
  disk_gb            = var.disk_gb
  tags               = var.tags
  manage             = var.manage
  clone_vmid         = var.template_vm_id
  clone_node_name    = var.template_node
  clone_datastore_id = var.storage
  agent_enabled      = true
  ipv4_address       = var.ipv4_address
  ipv4_gateway       = var.lan_gateway
  dns_servers        = var.dns_servers
  user_data_file_id  = try(proxmox_virtual_environment_file.cloud_init[0].id, null)
  ha_enabled         = true
  ha_nodes           = local.ordered_ha_nodes
  description        = "piggies-reporting: Apache Superset BI VM (6-12 GiB dynamic RAM)"
}

output "planned_guest" {
  description = "Normalized QEMU guest request (stub or live)."
  value       = module.guest.planned_guest
}

output "reporting" {
  description = "Stable identity + LAN endpoints for Piggies K8s integration."
  value = {
    vmid               = var.vmid
    name               = var.name
    node               = var.node
    ipv4_address       = var.ipv4_address
    ip                 = local.ip_only
    superset_port      = var.superset_port
    superset_lan_url   = "http://${local.ip_only}:${var.superset_port}/bi"
    superset_embed_url = "https://piggies.agroinversionesrbsas.com/bi"
    postgres_host      = "172.16.20.10:5432"
    memory_min_mb      = var.memory_min_mb
    memory_max_mb      = var.memory_mb
    bootstrap_addons   = "stacks/piggies-reporting/addons/"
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
  value = module.guest.ha_rule
}

variable "vmid" {
  type = number
  validation {
    condition     = var.vmid >= 200 && var.vmid <= 899
    error_message = "vmid must be in apps band 200–899."
  }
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
  description = "PVE storage for rootfs. Use HA-capable shared storage (e.g. truenas-nfs-main) when ha_enabled."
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

variable "tags" {
  type        = list(string)
  description = "Proxmox guest tags (alphanumeric, '.', '_', '-' only; no '=')."
  default     = []

  validation {
    condition = alltrue([
      for t in var.tags : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", t))
    ])
    error_message = "Each tag must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ (Proxmox rejects characters like '=')."
  }
}

variable "manage" {
  type        = bool
  description = "When true, create proxmox_virtual_environment_container (requires ostemplate)."
  default     = false
}

variable "ostemplate" {
  type        = string
  description = "LXC template volume id when manage=true (e.g. truenas-nfs-media:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst)."
  default     = null
}

variable "os_type" {
  type    = string
  default = "debian"
}

variable "started" {
  type    = bool
  default = true
}

variable "timeout_delete" {
  type        = number
  description = <<-EOT
    Seconds allowed for CT destroy/replace. BPG always force-stops (ForceStop) before
    delete; this budget must exceed the PVE shutdown+force window (provider uses timeout-5).
  EOT
  default     = 300
}

variable "description" {
  type    = string
  default = "Managed by papita-terraform-proxmox-lab"
}

variable "unprivileged" {
  type    = bool
  default = true
}

variable "start_on_boot" {
  type        = bool
  description = "PVE start-on-boot flag. Keep true for production guests; set false for throwaway sandbox guests."
  default     = true
}

variable "nesting" {
  type        = bool
  description = "Enable LXC nesting (required for Docker-in-LXC and many OCI runtimes)."
  default     = false
}

variable "keyctl" {
  type        = bool
  description = "Enable LXC keyctl (needed with nesting for Docker-in-LXC). Unset (null) when false to keep existing guests unchanged. Live keyctl drift is ignored because only root@pam can change the flag."
  default     = false
}

variable "ssh_public_keys" {
  type        = list(string)
  description = "Public keys for the CT root account via cloud-init style user_account. Empty keeps today's behaviour (no user_account block)."
  default     = []
}

variable "startup" {
  type = object({
    order      = optional(number)
    up_delay   = optional(number)
    down_delay = optional(number)
  })
  description = "PVE startup order and delays (power controller / boot ordering). null keeps today's behaviour (no startup block)."
  default     = null
}

variable "max_restart" {
  type        = number
  description = "HA max_restart when ha_enabled."
  default     = 10
}

variable "max_relocate" {
  type        = number
  description = "HA max_relocate when ha_enabled. Use 0 for node-local storage (e.g. local-lvm) so HA restarts in place and never attempts a migration. null keeps the provider default."
  default     = null

  validation {
    # Ternary, not ||: Terraform < 1.12 does not short-circuit, so floor(null) would fail.
    condition     = var.max_relocate == null ? true : (var.max_relocate >= 0 && floor(var.max_relocate) == var.max_relocate)
    error_message = "max_relocate must be null or a non-negative integer."
  }
}

variable "mtu" {
  type        = number
  description = "Optional LXC network interface MTU (e.g. 1450 for VXLAN EVPN VNets). null keeps Proxmox default (1500)."
  default     = null
}

variable "ipv4_address" {
  type        = string
  description = "Static IPv4 CIDR on LAN (e.g. 172.16.20.10/16), or \"dhcp\"."
  default     = "dhcp"
}

variable "ipv4_gateway" {
  type        = string
  description = "IPv4 gateway; required when ipv4_address is static. Omit for dhcp."
  default     = null
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "ha_enabled" {
  type        = bool
  description = "Enroll CT in Proxmox HA when manage=true."
  default     = false
}

variable "ha_nodes" {
  type        = list(string)
  description = "PVE nodes for HA node-affinity when ha_enabled (PVE 9+; replaces legacy ha_group)."
  default     = null
}

variable "firewall" {
  type        = bool
  description = "Enable PVE host firewall on the CT NIC (rules enforced elsewhere / on host)."
  default     = true
}

variable "protection" {
  type        = bool
  description = "Enable Proxmox delete/destroy protection on the CT."
  default     = false
}

variable "nic_name" {
  type    = string
  default = "eth0"
}

locals {
  static_ip = var.ipv4_address != "dhcp"

  ha_node_priorities = var.ha_nodes == null ? {} : {
    for idx, n in var.ha_nodes : n => length(var.ha_nodes) - idx
  }

  planned_guest = {
    vmid          = var.vmid
    name          = var.name
    node          = var.node
    bridge        = var.bridge
    storage       = var.storage
    cores         = var.cores
    memory_mb     = var.memory_mb
    disk_gb       = var.disk_gb
    tags          = var.tags
    managed       = var.manage
    ostemplate    = var.ostemplate
    ipv4_address  = var.ipv4_address
    ipv4_gateway  = var.ipv4_gateway
    ha_enabled    = var.ha_enabled
    ha_nodes      = var.ha_nodes
    ha_rule       = var.ha_enabled ? "lxc-ct-${var.vmid}" : null
    firewall      = var.firewall
    protection    = var.protection
    unprivileged  = var.unprivileged
    nesting       = var.nesting
    phase         = var.manage ? "live" : "stub"
    guest_kind    = "lxc"
    egress_policy = "lan_reachable; deny_wan_except_updates (enforce on pfSense / PVE FW)"
  }
}

check "ostemplate_required_when_manage" {
  assert {
    condition     = !var.manage || var.ostemplate != null
    error_message = "manage=true requires ostemplate (PVE vztmpl volume id)."
  }
}

check "ha_nodes_required_when_ha" {
  assert {
    condition     = var.ha_enabled ? (var.ha_nodes != null && length(var.ha_nodes) > 0) : true
    error_message = "ha_enabled=true requires ha_nodes (PVE 9+ node-affinity list)."
  }
}

check "gateway_required_for_static_ip" {
  assert {
    condition     = !local.static_ip || var.ipv4_gateway != null
    error_message = "Static ipv4_address requires ipv4_gateway."
  }
}

resource "proxmox_virtual_environment_container" "guest" {
  count = var.manage ? 1 : 0

  description   = var.description
  tags          = sort(var.tags)
  node_name     = var.node
  vm_id         = var.vmid
  started       = var.started
  unprivileged  = var.unprivileged
  protection    = var.protection
  start_on_boot = var.start_on_boot

  # BPG has no stop_on_destroy for CTs; containerDelete always Shutdown(ForceStop=true).
  # Raise timeout_delete so hung OCI/LXC guests still force-stop during replace.
  timeout_delete   = var.timeout_delete
  purge_on_destroy = true

  features {
    nesting = var.nesting
    keyctl  = var.keyctl ? true : null
  }

  dynamic "startup" {
    for_each = var.startup == null ? [] : [var.startup]
    content {
      order      = startup.value.order
      up_delay   = startup.value.up_delay
      down_delay = startup.value.down_delay
    }
  }

  cpu {
    cores = var.cores
  }

  memory {
    dedicated = var.memory_mb
    swap      = 0
  }

  disk {
    datastore_id = var.storage
    size         = var.disk_gb
  }

  network_interface {
    name     = var.nic_name
    bridge   = var.bridge
    firewall = var.firewall
    mtu      = var.mtu
  }

  initialization {
    hostname = var.name
    dns {
      servers = var.dns_servers
    }
    dynamic "user_account" {
      for_each = length(var.ssh_public_keys) == 0 ? [] : [1]
      content {
        keys = var.ssh_public_keys
      }
    }
    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = local.static_ip ? var.ipv4_gateway : null
      }
    }
  }

  operating_system {
    template_file_id = var.ostemplate
    type             = var.os_type
  }

  lifecycle {
    # Proxmox allows keyctl changes only for root@pam. Terraform creates with
    # keyctl unset; a later root enable must not show up as drift the API token
    # cannot revert. Nesting stays tracked.
    # Proxmox HA owns runtime node placement after creation; changing node_name
    # must not force destroy/recreate on live-migrated or failed-over CTs.
    ignore_changes = [features[0].keyctl, node_name]
  }
}

resource "proxmox_haresource" "guest" {
  count = var.manage && var.ha_enabled ? 1 : 0

  # PVE 9+: do not set group — HA groups were migrated to rules.
  resource_id  = "ct:${var.vmid}"
  state        = "started"
  max_restart  = var.max_restart
  max_relocate = var.max_relocate
  comment      = "Managed by papita-terraform-proxmox-lab"

  depends_on = [proxmox_virtual_environment_container.guest]
}

resource "proxmox_harule" "guest" {
  count = var.manage && var.ha_enabled ? 1 : 0

  rule      = "lxc-ct-${var.vmid}"
  type      = "node-affinity"
  comment   = "Managed by papita-terraform-proxmox-lab"
  resources = [proxmox_haresource.guest[0].resource_id]
  nodes     = local.ha_node_priorities
  strict    = false

  depends_on = [proxmox_haresource.guest]
}

output "planned_guest" {
  description = "Normalized LXC guest request (stub or live)."
  value       = local.planned_guest
}

output "vmid" {
  value = var.vmid
}

output "name" {
  value = var.name
}

output "vm_id" {
  description = "Created container id when manage=true."
  value       = try(proxmox_virtual_environment_container.guest[0].vm_id, null)
}

output "ha_resource_id" {
  description = "HA resource id when enrolled."
  value       = try(proxmox_haresource.guest[0].resource_id, null)
}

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
  type = string
}

variable "cores" {
  type    = number
  default = 2
}

variable "memory_mb" {
  type        = number
  description = "Dedicated (maximum ceiling) memory in MiB."
  default     = 2048
}

variable "floating_memory_mb" {
  type        = number
  description = "Optional virtio-balloon minimum (floating) memory floor in MiB for dynamic RAM scaling (e.g. 6144 min -> 12288 dedicated max)."
  default     = null
}

variable "disk_gb" {
  type    = number
  default = 32
}

variable "cpu_type" {
  type    = string
  default = "x86-64-v2-AES"
}

variable "agent_enabled" {
  type        = bool
  description = "Enable QEMU guest agent (true for template 9000 debian-13-genericcloud clones)."
  default     = false
}

variable "clone_node_name" {
  type        = string
  description = "Source node hosting clone_vmid template when cloning across nodes."
  default     = null
}

variable "clone_datastore_id" {
  type        = string
  description = "Target datastore for full clone."
  default     = null
}

variable "ipv4_address" {
  type        = string
  description = "Static IPv4 CIDR on LAN (e.g. 172.16.20.12/16), or \"dhcp\"."
  default     = "dhcp"
}

variable "ipv4_gateway" {
  type        = string
  description = "IPv4 gateway; required when ipv4_address is static."
  default     = null
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "dns_domain" {
  type    = string
  default = null
}

variable "user_data_file_id" {
  type        = string
  description = "Optional cloud-init snippet volume id on truenas-nfs-media."
  default     = null
}

variable "ha_enabled" {
  type        = bool
  description = "Enroll VM in Proxmox HA when manage=true."
  default     = false
}

variable "max_restart" {
  type        = number
  description = "HA max_restart when ha_enabled."
  default     = 3
}

variable "max_relocate" {
  type        = number
  description = "HA max_relocate when ha_enabled. Use 0 for node-local storage (e.g. local-lvm) so HA restarts in place and never attempts a migration."
  default     = 3

  validation {
    condition     = var.max_relocate >= 0 && floor(var.max_relocate) == var.max_relocate
    error_message = "max_relocate must be a non-negative integer."
  }
}

variable "ha_nodes" {
  type        = list(string)
  description = "Ordered PVE nodes for HA node-affinity rule when ha_enabled=true (first node has highest priority)."
  default     = null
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
  description = "When true, create proxmox_virtual_environment_vm (requires clone_vmid)."
  default     = false
}

variable "clone_vmid" {
  type        = number
  description = "Template/source VMID to full-clone when manage=true."
  default     = null
}

variable "started" {
  type    = bool
  default = true
}

variable "stop_on_destroy" {
  type        = bool
  description = "Force-stop (not ACPI shutdown) the VM before destroy/replace. Required for hung guests."
  default     = true
}

variable "timeout_stop_vm" {
  type        = number
  description = "Seconds to wait for VM stop during destroy/replace."
  default     = 300
}

variable "description" {
  type    = string
  default = "Managed by papita-terraform-proxmox-lab"
}

variable "firewall" {
  type        = bool
  description = "Enable PVE host firewall on the VM NIC."
  default     = true
}

variable "protection" {
  type        = bool
  description = "Enable Proxmox delete/destroy protection on the VM."
  default     = false
}

locals {
  static_ip = var.ipv4_address != "dhcp"

  ha_node_priorities = var.ha_nodes == null ? {} : {
    for idx, n in var.ha_nodes : n => length(var.ha_nodes) - idx
  }

  planned_guest = {
    vmid               = var.vmid
    name               = var.name
    node               = var.node
    bridge             = var.bridge
    storage            = var.storage
    cores              = var.cores
    memory_mb          = var.memory_mb
    floating_memory_mb = coalesce(var.floating_memory_mb, var.memory_mb)
    disk_gb            = var.disk_gb
    tags               = var.tags
    managed            = var.manage
    clone_vmid         = var.clone_vmid
    ipv4_address       = var.ipv4_address
    ipv4_gateway       = var.ipv4_gateway
    ha_enabled         = var.ha_enabled
    ha_nodes           = var.ha_nodes
    ha_rule            = var.ha_enabled ? "qemu-vm-${var.vmid}" : null
    firewall           = var.firewall
    protection         = var.protection
    phase              = var.manage ? "live" : "stub"
  }
}

check "clone_required_when_manage" {
  assert {
    condition     = !var.manage || var.clone_vmid != null
    error_message = "manage=true requires clone_vmid (lab template VMID)."
  }
}

check "floating_memory_bounds" {
  assert {
    condition     = var.floating_memory_mb == null ? true : (var.floating_memory_mb >= 512 && var.floating_memory_mb <= var.memory_mb)
    error_message = "floating_memory_mb must be between 512 MiB and memory_mb."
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

resource "proxmox_virtual_environment_vm" "guest" {
  count = var.manage ? 1 : 0

  name        = var.name
  description = var.description
  tags        = sort(var.tags)
  node_name   = var.node
  vm_id       = var.vmid
  started     = var.started
  on_boot     = true
  protection  = var.protection

  stop_on_destroy = var.stop_on_destroy
  timeout_stop_vm = var.timeout_stop_vm

  agent {
    enabled = var.agent_enabled
  }

  cpu {
    cores = var.cores
    type  = var.cpu_type
  }

  memory {
    dedicated = var.memory_mb
    floating  = coalesce(var.floating_memory_mb, var.memory_mb)
  }

  clone {
    vm_id        = var.clone_vmid
    node_name    = var.clone_node_name
    datastore_id = coalesce(var.clone_datastore_id, var.storage)
    full         = true
  }

  disk {
    datastore_id = var.storage
    interface    = "scsi0"
    size         = var.disk_gb
  }

  network_device {
    bridge   = var.bridge
    model    = "virtio"
    firewall = var.firewall
  }

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id      = var.storage
    user_data_file_id = var.user_data_file_id

    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = local.static_ip ? var.ipv4_gateway : null
      }
    }

    dns {
      servers = var.dns_servers
      domain  = var.dns_domain
    }
  }

  lifecycle {
    ignore_changes = [initialization, node_name]
  }
}

resource "proxmox_haresource" "guest" {
  count = var.manage && var.ha_enabled ? 1 : 0

  resource_id  = "vm:${var.vmid}"
  state        = "started"
  max_restart  = var.max_restart
  max_relocate = var.max_relocate
  comment      = "Managed by papita-terraform-proxmox-lab (${var.name})"

  depends_on = [proxmox_virtual_environment_vm.guest]
}

resource "proxmox_harule" "guest" {
  count = var.manage && var.ha_enabled ? 1 : 0

  rule      = "qemu-vm-${var.vmid}"
  type      = "node-affinity"
  comment   = "Managed by papita-terraform-proxmox-lab (${var.name})"
  resources = [proxmox_haresource.guest[0].resource_id]
  nodes     = local.ha_node_priorities
  strict    = false

  depends_on = [proxmox_haresource.guest]
}

output "planned_guest" {
  description = "Normalized guest request (stub or live)."
  value       = local.planned_guest
}

output "vmid" {
  value = var.vmid
}

output "name" {
  value = var.name
}

output "vm_id" {
  description = "Created VM id when manage=true."
  value       = try(proxmox_virtual_environment_vm.guest[0].vm_id, null)
}

output "ha_resource_id" {
  description = "HA resource id when enrolled."
  value       = try(proxmox_haresource.guest[0].resource_id, null)
}

output "ha_rule" {
  description = "HA node-affinity rule name when enrolled."
  value       = local.planned_guest.ha_rule
}

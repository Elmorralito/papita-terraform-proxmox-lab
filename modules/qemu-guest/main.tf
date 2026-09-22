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

locals {
  planned_guest = {
    vmid       = var.vmid
    name       = var.name
    node       = var.node
    bridge     = var.bridge
    storage    = var.storage
    cores      = var.cores
    memory_mb  = var.memory_mb
    disk_gb    = var.disk_gb
    tags       = var.tags
    managed    = var.manage
    clone_vmid = var.clone_vmid
    phase      = var.manage ? "live" : "stub"
  }
}

check "clone_required_when_manage" {
  assert {
    condition     = !var.manage || var.clone_vmid != null
    error_message = "manage=true requires clone_vmid (lab template VMID)."
  }
}

resource "proxmox_virtual_environment_vm" "guest" {
  count = var.manage ? 1 : 0

  name        = var.name
  description = var.description
  tags        = var.tags
  node_name   = var.node
  vm_id       = var.vmid
  started     = var.started

  # Replace/destroy: hard-stop instead of ACPI shutdown so stuck guests still tear down.
  # (qemu module pins bpg/proxmox ~> 0.73; purge_on_destroy is not in that schema.)
  stop_on_destroy = var.stop_on_destroy
  timeout_stop_vm = var.timeout_stop_vm

  agent {
    enabled = false
  }

  cpu {
    cores = var.cores
    type  = "host"
  }

  memory {
    dedicated = var.memory_mb
  }

  clone {
    vm_id = var.clone_vmid
    full  = true
  }

  disk {
    datastore_id = var.storage
    interface    = "scsi0"
    size         = var.disk_gb
  }

  network_device {
    bridge = var.bridge
  }

  operating_system {
    type = "l26"
  }

  initialization {
    datastore_id = var.storage
    ip_config {
      ipv4 {
        address = "dhcp"
      }
    }
  }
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

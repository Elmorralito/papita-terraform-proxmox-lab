variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of MinIO remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from MinIO. Mutually exclusive with use_fixture in practice."
  default     = false
}

variable "hub_state_bucket" {
  type    = string
  default = "papita-tfstate"
}

variable "hub_state_key" {
  type    = string
  default = "proxmox-lab/lab/terraform.tfstate"
}

variable "minio_endpoint" {
  type        = string
  description = "S3 API endpoint (Tailscale or LAN)."
  default     = "http://100.81.26.61:9000"
}

variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "manage" {
  type        = bool
  description = "When true, create the Debian LXC on Proxmox (requires ostemplate)."
  default     = false
}

variable "ostemplate" {
  type        = string
  description = "LXC template volume id when manage=true (registry / TF_VAR_ostemplate)."
  default     = null
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN CIDR for the monitoring CT."
  default     = "172.16.20.11/16"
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

variable "sandbox_pr" {
  type        = number
  description = <<-EOT
    When set (CI PR sandbox), isolate guests from production: unique name/VMID/IP
    and smaller disk. Null means production defaults (VMID 231, 64G).
    Sandbox VMIDs use band 850–899; never overlap production 231.
  EOT
  default     = null
  nullable    = true

  validation {
    condition     = var.sandbox_pr == null ? true : var.sandbox_pr > 0
    error_message = "sandbox_pr must be null or a positive PR number."
  }
}

variable "sandbox_vmid" {
  type        = number
  description = "Optional explicit sandbox VMID (850–899). CI preflight sets this after a free-slot check."
  default     = null
  nullable    = true

  validation {
    condition     = var.sandbox_vmid == null ? true : (var.sandbox_vmid >= 850 && var.sandbox_vmid <= 899)
    error_message = "sandbox_vmid must be null or in band 850–899."
  }
}

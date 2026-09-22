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
  description = "When true, pull OCI image and create the Postgres CT on Proxmox."
  default     = false
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN CIDR for the Postgres CT."
  default     = "172.16.20.10/16"
}

variable "postgres_oci_reference" {
  type        = string
  description = "Pinned official postgres OCI reference."
  default     = "docker.io/library/postgres:18"
}

variable "credential_rotation_epoch" {
  type        = number
  description = "Bump to regenerate POSTGRES_PASSWORD (see module credentials_rotation)."
  default     = 1
}

variable "sandbox_pr" {
  type        = number
  description = <<-EOT
    When set (CI PR sandbox), isolate guests from production: unique name/VMID/IP
    and small disks (8G/8G). Null means production defaults (VMID 230, 16G/128G).
    Sandbox VMIDs use band 850–899; never overlap production 230.
  EOT
  default     = null
  nullable    = true

  validation {
    # Ternary avoids evaluating `> 0` when null (TF || still evaluates both sides).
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

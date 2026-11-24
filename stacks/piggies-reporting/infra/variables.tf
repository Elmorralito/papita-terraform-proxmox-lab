variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of AWS S3 remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from AWS S3."
  default     = false
}

variable "hub_state_bucket" {
  type    = string
  default = "papita-project-tfstate-946033678981-us-east-2-an"
}

variable "hub_state_key" {
  type    = string
  default = "proxmox-lab/lab/terraform.tfstate"
}

variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "manage" {
  type        = bool
  description = "When true, clone template 9000 and create the Debian QEMU VM on Proxmox."
  default     = false
}

variable "preferred_node" {
  type        = string
  description = "Preferred PVE node for piggies-reporting VM (pve-003 has 16 cores and 18.5 GiB free RAM)."
  default     = "pve-003"
}

variable "template_vm_id" {
  type    = number
  default = 9000
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN CIDR for the piggies-reporting VM."
  default     = "172.16.20.12/16"
}

variable "ssh_public_key" {
  type        = string
  description = "Operator SSH public key for cloud-init (debian). Empty → load from ssh_public_key_file when manage=true."
  default     = ""
  sensitive   = true
}

variable "ssh_public_key_file" {
  type        = string
  description = "Path to an SSH public key file used when ssh_public_key is empty (Atlantis sets TF_VAR_ssh_public_key_file)."
  default     = "/home/nkwn/.ssh/id_ed25519.pub"
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type        = number
  description = "Dedicated ceiling RAM in MiB (12 GiB default)."
  default     = 12288
}

variable "memory_min_mb" {
  type        = number
  description = "Virtio-balloon minimum guaranteed RAM in MiB (6 GiB default)."
  default     = 6144
}

variable "disk_gb" {
  type    = number
  default = 40
}

variable "sandbox_pr" {
  type        = number
  description = "Optional CI PR sandbox number (VMID 850–899)."
  default     = null
  nullable    = true

  validation {
    condition     = var.sandbox_pr == null ? true : var.sandbox_pr > 0
    error_message = "sandbox_pr must be null or a positive PR number."
  }
}

variable "sandbox_vmid" {
  type        = number
  description = "Optional explicit sandbox VMID (850–899)."
  default     = null
  nullable    = true

  validation {
    condition     = var.sandbox_vmid == null ? true : (var.sandbox_vmid >= 850 && var.sandbox_vmid <= 899)
    error_message = "sandbox_vmid must be null or in band 850–899."
  }
}

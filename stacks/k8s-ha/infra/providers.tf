# Placeholder provider for fixture CI (count=0 resources → no API/SSH when manage=false).
# Live apply: set TF_VAR_proxmox_* from .secrets/proxmox-tf.env and SSH key for snippets upload.

variable "proxmox_api_token" {
  type      = string
  sensitive = true
  default   = null
}

variable "proxmox_ssh_username" {
  type        = string
  description = "SSH user for bpg/proxmox snippet/file uploads (API token alone is not enough)."
  default     = "root"
}

variable "proxmox_ssh_private_key_file" {
  type        = string
  description = "PEM private key path matching ssh_public_key. Null skips file-based SSH (CI stub)."
  default     = null
  nullable    = true
}

provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://127.0.0.1:8006/")
  api_token = coalesce(var.proxmox_api_token, "ci@pve!ci=00000000-0000-0000-0000-000000000000")
  insecure  = true

  ssh {
    username    = var.proxmox_ssh_username
    private_key = var.proxmox_ssh_private_key_file != null ? file(var.proxmox_ssh_private_key_file) : null
    # Force LAN ring0 addresses — API can return WAN IPs unreachable from the workstation.
    node {
      name    = "pve-001"
      address = "172.16.0.101"
    }
    node {
      name    = "pve-002"
      address = "172.16.0.102"
    }
    node {
      name    = "pve-003"
      address = "172.16.0.103"
    }
    node {
      name    = "pve-004"
      address = "172.16.0.104"
    }
  }
}

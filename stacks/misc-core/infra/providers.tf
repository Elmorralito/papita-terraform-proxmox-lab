# Placeholder provider for fixture CI (count=0 resources → no API calls when manage=false).
# Override with real PROXMOX_VE_* / TF_VAR_proxmox_api_token when manage=true.

variable "proxmox_api_token" {
  type      = string
  sensitive = true
  default   = null
}

variable "proxmox_insecure" {
  type        = bool
  description = "Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints)."
  default     = false
}

provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://127.0.0.1:8006/")
  api_token = coalesce(var.proxmox_api_token, "ci@pve!ci=00000000-0000-0000-0000-000000000000")
  insecure  = var.proxmox_insecure

  ssh {
    username = "root"
    # Force LAN ring0 — API/SSH can otherwise use MagicDNS names the runner cannot resolve.
    node {
      name    = "pve-001"
      address = "172.16.0.101"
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

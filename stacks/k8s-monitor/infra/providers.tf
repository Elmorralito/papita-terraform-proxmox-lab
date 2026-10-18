# Placeholder provider for fixture CI (count=0 resources → no API calls when manage=false).
# Override with real PROXMOX_VE_* / TF_VAR_proxmox_api_token when manage=true.

variable "proxmox_api_token" {
  type      = string
  sensitive = true
  default   = null
}

provider "proxmox" {
  endpoint  = coalesce(var.proxmox_endpoint, "https://127.0.0.1:8006/")
  api_token = coalesce(var.proxmox_api_token, "ci@pve!ci=00000000-0000-0000-0000-000000000000")
  insecure  = true

  ssh {
    username = "root"
    # Force LAN ring0 — API/SSH can otherwise use MagicDNS names the runner cannot resolve.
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

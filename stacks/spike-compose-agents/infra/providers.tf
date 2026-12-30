# Placeholder provider for offline validate/plan (manage=false creates no resources, no API calls).
# For a real plan, supply PROXMOX_VE_ENDPOINT / PROXMOX_VE_API_TOKEN through TF_VAR_*.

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
  endpoint  = coalesce(var.proxmox_endpoint, "https://192.0.2.1:8006/")
  api_token = coalesce(var.proxmox_api_token, "ci@pve!ci=00000000-0000-0000-0000-000000000000")
  insecure  = var.proxmox_insecure
}

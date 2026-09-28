terraform {
  required_version = ">= 1.9.0"

  # Pinned for upcoming guest modules; not configured in providers.tf until first proxmox_* resource.
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.114.0"
    }
  }
}

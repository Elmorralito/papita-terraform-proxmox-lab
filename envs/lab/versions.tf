terraform {
  required_version = ">= 1.11.0"

  # Pinned for upcoming guest modules; not configured in providers.tf until first proxmox_* resource.
  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.118.0"
    }
  }
}

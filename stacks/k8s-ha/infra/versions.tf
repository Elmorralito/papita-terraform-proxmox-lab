terraform {
  # CI confirm: papita_proxmox_tf key + Terraformer apply path (2026-09-23).
  required_version = ">= 1.11.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.125.1"
    }
  }
}

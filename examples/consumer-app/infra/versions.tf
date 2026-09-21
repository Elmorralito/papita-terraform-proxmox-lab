terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.73.0"
    }
  }
}

# Optional client state backend (Phase 2). Phase 1 fixture mode uses -backend=false.
# terraform {
#   backend "s3" {}
# }

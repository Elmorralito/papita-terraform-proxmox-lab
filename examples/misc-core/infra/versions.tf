terraform {
  required_version = ">= 1.9.0"

  required_providers {
    proxmox = {
      source  = "bpg/proxmox"
      version = "~> 0.73.0"
    }
  }
}

# Live MinIO backend is injected by CI/reusable-iac (backend.generated.tf + backend.hcl).
# Fixture: terraform init -backend=false (local state).

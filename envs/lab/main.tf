module "cluster_facts" {
  source = "../../modules/cluster-facts"

  last_verified   = var.last_verified
  live_reconciled = var.live_reconciled
}

# Intentionally empty of proxmox_* resources.
# Existing guests 100/101 remain unmanaged inventory (see module output unmanaged_guests).

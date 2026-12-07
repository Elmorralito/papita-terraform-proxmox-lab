module "cluster_facts" {
  source = "../../modules/cluster-facts"

  last_verified   = var.last_verified
  live_reconciled = var.live_reconciled
}

# Intentionally empty of proxmox_* resources.
# Existing unmanaged guest CT 232 (papita-lab-runner) is tracked as inventory only (see module output unmanaged_guests).

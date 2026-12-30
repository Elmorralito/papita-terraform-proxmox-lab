/**
 * VM-265 (piggies-db): dedicated isolated QEMU VM for Piggies-VetPharma-Track
 * production PostgreSQL.
 *
 * Isolates regulated VetPharma VFD/ledger data from shared CT-230 (misc-core-postgres):
 * - Dedicated QEMU kernel boundary (cloned from template 9000 on pve-001)
 * - 4 vCPU / 8 GiB RAM / 64 GiB HA disk on truenas-nfs-pve
 * - Proxmox delete protection enabled (protection = true)
 * - Strict PVE firewall: TCP 5432 allowed ONLY from CT-264 (172.16.20.64)
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab       = module.cluster_facts
  manage    = var.manage
  attach_fw = var.manage && var.attach_piggies_db_group
  ha_nodes  = ["pve-002", "pve-003", "pve-001", "pve-004", "pve-005"]
}

module "piggies_db" {
  source = "../../../modules/qemu-guest"

  manage            = local.manage
  vmid              = 265
  name              = "piggies-db"
  node              = var.node
  clone_vmid        = var.clone_vmid
  clone_node_name   = local.lab.entry_node
  bridge            = local.lab.network.bridges.lan.name
  storage           = local.lab.ha.shared_disk_storage_id
  cores             = var.cores
  memory_mb         = var.memory_mb
  disk_gb           = var.disk_gb
  agent_enabled     = true
  firewall          = true
  protection        = true
  ha_enabled        = true
  max_restart       = 10
  max_relocate      = 3
  ha_nodes          = local.ha_nodes
  ipv4_address      = var.ipv4_address
  ipv4_gateway      = local.lab.network.lan_gateway
  dns_servers       = [local.lab.network.lan_gateway]
  user_data_file_id = var.user_data_file_id
  tags              = ["papita", "piggies-db", "role-postgres", "power-core"]
  description       = "Dedicated isolated PostgreSQL VM for Piggies-VetPharma-Track prod (HA, firewall-locked to CT-264)."
}

resource "proxmox_virtual_environment_firewall_options" "piggies_db" {
  count = local.attach_fw ? 1 : 0

  node_name     = var.node
  vm_id         = 265
  enabled       = true
  dhcp          = false
  ipfilter      = false
  macfilter     = true
  ndp           = true
  input_policy  = "DROP"
  output_policy = "ACCEPT"

  lifecycle {
    ignore_changes = [node_name]
  }

  depends_on = [module.piggies_db]
}

resource "proxmox_virtual_environment_firewall_rules" "piggies_db" {
  count = local.attach_fw ? 1 : 0

  node_name = var.node
  vm_id     = 265

  rule {
    security_group = "piggies-db"
    iface          = "net0"
    comment        = "Dedicated Piggies DB security group (5432 strictly from CT-264)"
  }

  lifecycle {
    ignore_changes = [node_name]
  }

  depends_on = [proxmox_virtual_environment_firewall_options.piggies_db]
}

output "planned_guest" {
  value = module.piggies_db.planned_guest
}

output "firewall_attached" {
  value = local.attach_fw
}

output "ci_mode" {
  value = {
    use_fixture      = var.use_fixture
    use_remote_state = var.use_remote_state
    requested_manage = var.manage
    requested_attach = var.attach_piggies_db_group
  }
}

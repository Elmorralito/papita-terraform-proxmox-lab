data "terraform_remote_state" "papita_lab" {
  count = var.use_fixture ? 0 : (var.use_remote_state ? 1 : 0)

  backend = "s3"
  config = {
    bucket  = var.hub_state_bucket
    key     = var.hub_state_key
    region  = "us-east-2"
    encrypt = true
  }
}

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  fixture = jsondecode(file("${path.module}/spoke_contract.fixture.json"))
  contract = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )
  lab = merge(local.contract, {
    nodes      = module.cluster_facts.nodes
    ha_nodes   = module.cluster_facts.ha.nodes
    entry_node = module.cluster_facts.entry_node
  })

  sandbox    = var.sandbox_pr != null
  guest_vmid = local.sandbox ? coalesce(var.sandbox_vmid, 850 + (var.sandbox_pr % 50)) : 235
  guest_name = local.sandbox ? "piggies-reporting-pr-${var.sandbox_pr}" : "piggies-reporting"
  guest_ipv4 = local.sandbox ? "172.16.20.${local.guest_vmid - 700}/16" : var.ipv4_address
  guest_disk = local.sandbox ? 20 : var.disk_gb

  # Match stacks/k8s-ha: Atlantis exports TF_VAR_ssh_public_key_file via papita_export_lab_ssh.
  ssh_public_key = trimspace(
    var.ssh_public_key != "" ? var.ssh_public_key : try(file(var.ssh_public_key_file), "")
  )
}

check "ssh_key_when_manage" {
  assert {
    condition     = !var.manage || local.ssh_public_key != ""
    error_message = "manage=true requires ssh_public_key or a readable ssh_public_key_file (cloud-init for debian@172.16.20.12)."
  }
}

module "reporting" {
  source = "../../../modules/piggies-reporting"

  vmid              = local.guest_vmid
  name              = local.guest_name
  node              = var.preferred_node
  template_node     = local.lab.entry_node
  template_vm_id    = var.template_vm_id
  snippet_datastore = try(local.lab.storage_ids.media, "truenas-nfs-media")
  bridge            = local.lab.default_bridge
  storage           = local.lab.ha_disk_storage
  ha_nodes          = sort(keys(local.lab.nodes))
  lan_gateway       = local.lab.network.lan_gateway
  lan_cidr          = local.lab.network.lan_cidr
  ipv4_address      = local.guest_ipv4
  dns_servers       = [local.lab.network.lan_gateway]
  manage            = var.manage
  ssh_public_key    = local.ssh_public_key
  cores             = var.cores
  memory_mb         = var.memory_mb
  memory_min_mb     = var.memory_min_mb
  disk_gb           = local.guest_disk
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "contract_version" {
  value = try(local.lab.contract_version, "1")
}

output "live_reconciled" {
  value = local.lab.live_reconciled
}

output "planned_guest" {
  value = module.reporting.planned_guest
}

output "reporting" {
  value = module.reporting.reporting
}

output "ha_group" {
  value = try(local.lab.ha_group, null)
}

output "ha_nodes" {
  value = try(local.lab.ha_nodes, [for n, _ in local.lab.nodes : n])
}

output "ha_rule" {
  value = module.reporting.ha_rule
}

output "ha_disk_storage" {
  value = local.lab.ha_disk_storage
}

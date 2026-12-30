/**
 * PVE SDN EVPN overlay stack (P2c).
 * Creates BGP-EVPN controller (evpnlab, ASN 65000), EVPN VXLAN zone (zpapita,
 * MTU 1450, UDP 4789), and tier VNets (vnrunner, vnapp, vndb, vnlab, plus
 * optional canary vntest) over the unmanaged TP-Link LS1005G underlay.
 *
 * Honour var.manage: PR/fixture plans keep default false (no API writes);
 * Terraformer apply sets TF_VAR_manage=true and applies SDN cluster-wide.
 * Existing guests on vmbr0 are unaffected until migrated in Phases 2-4.
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab   = module.cluster_facts
  peers = sort([for node in values(local.lab.nodes) : node.ring0_addr])

  base_vnets = {
    vnrunner = {
      tag           = 10100
      alias         = "CI runner tier (ct:232)"
      cidr          = "10.20.10.0/24"
      gateway       = "10.20.10.1"
      snat          = false
      isolate_ports = false
    }
    vnapp = {
      tag           = 10200
      alias         = "App tier (hatchet, smm, piggies-prod)"
      cidr          = "10.20.20.0/24"
      gateway       = "10.20.20.1"
      snat          = false
      isolate_ports = false
    }
    vndb = {
      tag           = 10300
      alias         = "Database tier (ct:230, vm:265 — no WAN egress)"
      cidr          = "10.20.30.0/24"
      gateway       = "10.20.30.1"
      snat          = false
      isolate_ports = true
    }
    vnlab = {
      tag           = 10400
      alias         = "GPU / lab tier (ct:234 kev-005)"
      cidr          = "10.20.40.0/24"
      gateway       = "10.20.40.1"
      snat          = true
      isolate_ports = false
    }
  }

  canary_vnet = var.enable_canary_vnet ? {
    vntest = {
      tag           = 10099
      alias         = "Phase 1 canary validation VNet"
      cidr          = "10.20.99.0/24"
      gateway       = "10.20.99.1"
      snat          = true
      isolate_ports = false
    }
  } : {}

  vnets = merge(local.base_vnets, local.canary_vnet)
}

module "sdn" {
  source = "../../../modules/pve-sdn"

  manage                   = var.manage
  controller_id            = "evpnlab"
  asn                      = 65000
  peers                    = local.peers
  zone_id                  = "zpapita"
  vrf_vxlan                = 10000
  mtu                      = 1450
  exit_nodes               = ["pve-001", "pve-003"]
  primary_exit_node        = "pve-001"
  exit_nodes_local_routing = true
  advertise_subnets        = true
  vnets                    = local.vnets
}

output "planned_sdn" {
  description = "Normalized EVPN controller, zone, and VNet configuration."
  value       = module.sdn.planned_sdn
}

output "vnet_ids" {
  description = "Sorted list of configured VNet IDs."
  value       = module.sdn.vnet_ids
}

output "manage_pinned" {
  description = "Whether SDN resources are managed in this plan."
  value       = var.manage
}

output "ci_mode" {
  description = "Terraformer mode metadata for plan inspection."
  value = {
    use_fixture      = var.use_fixture
    use_remote_state = var.use_remote_state
    requested_manage = var.manage
  }
}

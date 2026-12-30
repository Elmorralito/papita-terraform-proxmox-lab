# Offline checks for P2c EVPN SDN overlay. Plan only; providers mocked.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  manage           = false
  use_fixture      = true
  use_remote_state = false
}

run "evpn_zone_uses_safe_mtu_and_all_five_peers" {
  command = plan

  assert {
    condition     = output.planned_sdn.zone.mtu == 1450
    error_message = "EVPN zone MTU must be 1450 for 50-byte VXLAN overhead over 1500-byte Ethernet"
  }

  assert {
    condition     = length(output.planned_sdn.controller.peers) == 5
    error_message = "EVPN controller must peer with all 5 PVE cluster nodes"
  }

  assert {
    condition     = output.planned_sdn.zone.primary_exit_node == "pve-001"
    error_message = "Primary EVPN exit node must be pve-001 to match OpenWrt static route 10.20.0.0/16 -> 172.16.0.101"
  }
}

run "vnets_cover_all_tiers_and_isolate_db_ports" {
  command = plan

  assert {
    condition     = alltrue([for v in ["vnrunner", "vnapp", "vndb", "vnlab", "vntest"] : contains(output.vnet_ids, v)])
    error_message = "All expected tier VNets (and canary vntest) must be planned"
  }

  assert {
    condition     = output.planned_sdn.vnets.vndb.isolate_ports == true && output.planned_sdn.vnets.vndb.snat == false
    error_message = "vndb must isolate guest-to-guest ports and disable SNAT"
  }

  assert {
    condition     = output.planned_sdn.vnets.vnapp.snat == false && output.planned_sdn.vnets.vnrunner.snat == false
    error_message = "vnapp and vnrunner use routed egress via OpenWrt static route (snat = false)"
  }
}

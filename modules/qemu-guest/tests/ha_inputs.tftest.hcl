# Offline tests (mock provider): HA limits are inputs, defaults equal the old hardcoded 3/3.

mock_provider "proxmox" {}

variables {
  vmid       = 300
  name       = "test-vm"
  node       = "node-a"
  bridge     = "vmbr0"
  storage    = "local-lvm"
  manage     = true
  clone_vmid = 9000
  ha_enabled = true
  ha_nodes   = ["node-a"]
}

run "defaults_match_previous_values" {
  command = plan

  assert {
    condition     = proxmox_haresource.guest[0].max_restart == 3 && proxmox_haresource.guest[0].max_relocate == 3
    error_message = "defaults must stay 3/3"
  }
}

run "node_local_restart_in_place" {
  command = plan

  variables {
    max_relocate = 0
  }

  assert {
    condition     = proxmox_haresource.guest[0].max_relocate == 0
    error_message = "max_relocate=0 expected"
  }
}

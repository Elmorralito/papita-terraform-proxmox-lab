# Offline tests (mock provider): new inputs are opt-in and defaults keep existing guests unchanged.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  vmid       = 300
  name       = "test-guest"
  node       = "node-a"
  bridge     = "vmbr0"
  storage    = "local-lvm"
  manage     = true
  ostemplate = "media:vztmpl/example.tar.zst"
}

run "defaults_keep_existing_behaviour" {
  command = plan

  variables {
    ha_enabled = true
    ha_nodes   = ["node-a"]
  }

  assert {
    condition     = proxmox_virtual_environment_container.guest[0].features[0].keyctl == null
    error_message = "keyctl must stay unset by default"
  }
  assert {
    condition     = length(proxmox_virtual_environment_container.guest[0].startup) == 0
    error_message = "no startup block by default"
  }
  assert {
    condition     = length(proxmox_virtual_environment_container.guest[0].initialization[0].user_account) == 0
    error_message = "no user_account block by default"
  }
  assert {
    condition     = proxmox_haresource.guest[0].max_restart == 10 && proxmox_haresource.guest[0].max_relocate == null
    error_message = "HA defaults must match the previous hardcoded values"
  }
  assert {
    condition     = proxmox_virtual_environment_container.guest[0].start_on_boot == true
    error_message = "start_on_boot must default to true"
  }
}

run "sandbox_guest_skips_start_on_boot" {
  command = plan

  variables {
    start_on_boot = false
  }

  assert {
    condition     = proxmox_virtual_environment_container.guest[0].start_on_boot == false
    error_message = "start_on_boot=false must be honoured"
  }
}

run "compose_profile_inputs" {
  command = plan

  variables {
    nesting         = true
    keyctl          = true
    ssh_public_keys = ["ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIexample test@example.com"]
    startup         = { order = 20, up_delay = 30 }
    ha_enabled      = true
    ha_nodes        = ["node-a"]
    max_relocate    = 0
  }

  assert {
    condition     = proxmox_virtual_environment_container.guest[0].features[0].keyctl == true
    error_message = "keyctl should be enabled"
  }
  assert {
    condition     = one(proxmox_virtual_environment_container.guest[0].startup).order == 20
    error_message = "startup order should be applied"
  }
  assert {
    condition     = length(proxmox_virtual_environment_container.guest[0].initialization[0].user_account) == 1
    error_message = "user_account should carry the SSH keys"
  }
  assert {
    condition     = proxmox_haresource.guest[0].max_relocate == 0
    error_message = "restart-in-place requires max_relocate=0"
  }
}

run "rejects_negative_relocate" {
  command         = plan
  expect_failures = [var.max_relocate]

  variables {
    max_relocate = -1
  }
}

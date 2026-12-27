# Offline checks for the CT-HATCHET P1 stub. Plan only; providers mocked.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  manage                = false
  attach_stateful_group = false
  use_fixture           = true
  use_remote_state      = false
}

run "fixture_plan_creates_nothing" {
  command = plan

  assert {
    condition     = output.manage_pinned == false
    error_message = "fixture plans must keep manage false"
  }

  assert {
    condition     = output.attach_pinned == false
    error_message = "fixture plans must keep the stateful attach gated"
  }

  assert {
    condition     = output.planned_guest.vmid == 262
    error_message = "planned CT-HATCHET VMID stays 262"
  }

  assert {
    condition     = output.planned_attachments.hatchet.attached == false
    error_message = "planned attach stays stub until manage and attach are both true"
  }
}

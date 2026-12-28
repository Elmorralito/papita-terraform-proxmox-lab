# Offline checks for the prod Compose app guests. Plan only; providers mocked.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  manage           = false
  use_fixture      = true
  use_remote_state = false
}

run "fixture_plan_creates_nothing" {
  command = plan

  assert {
    condition     = output.manage_pinned == false
    error_message = "fixture plans must keep manage false"
  }

  assert {
    condition     = join(",", output.registry_keys) == "piggies-vetpharma-track-prod,save-ma-money-prod"
    error_message = "prod reads CT-SMM and PIGGIES_PROD from the registry"
  }

  assert {
    condition     = alltrue([for attachment in values(output.planned_attachments) : attachment.attached == false])
    error_message = "attachments stay stub until manage and attach are both true"
  }
}

run "live_plan_attaches_app_group" {
  command = plan

  variables {
    manage = true
  }

  assert {
    condition     = output.planned_guests["save-ma-money-prod"].vmid == 263
    error_message = "CT-SMM keeps VMID 263"
  }

  assert {
    condition     = output.planned_guests["piggies-vetpharma-track-prod"].vmid == 264
    error_message = "PIGGIES_PROD keeps VMID 264"
  }

  assert {
    condition     = alltrue([for attachment in values(output.planned_attachments) : attachment.attached && attachment.group == "app"])
    error_message = "manage=true with the default attach plans the app group on every guest"
  }
}

run "live_plan_can_detach" {
  command = plan

  variables {
    manage           = true
    attach_app_group = false
  }

  assert {
    condition     = alltrue([for attachment in values(output.planned_attachments) : attachment.attached == false])
    error_message = "attach_app_group=false plans a detach"
  }
}

run "other_env_reads_no_entries" {
  command = plan

  variables {
    env = "lab"
  }

  assert {
    condition     = length(output.registry_keys) == 0
    error_message = "the env filter keeps prod entries out of other states"
  }
}

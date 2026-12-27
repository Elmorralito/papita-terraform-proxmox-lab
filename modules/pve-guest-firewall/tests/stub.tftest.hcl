# Offline tests: attach stays stub unless manage and attach are both true.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  guests = {
    edge-a = {
      node_name    = "node-a"
      container_id = 260
      group        = "edge"
    }
    edge-b = {
      node_name    = "node-a"
      container_id = 261
      group        = "edge"
    }
  }
}

run "defaults_attach_nothing" {
  command = plan

  assert {
    condition     = length(output.attached_guest_ids) == 0
    error_message = "default flags must attach no guests"
  }
  assert {
    condition     = output.planned_attachments["edge-a"].phase == "stub" && output.planned_attachments["edge-a"].attached == false
    error_message = "default manage/attach must stay a stub"
  }
}

run "manage_without_attach_stays_stub" {
  command = plan

  variables {
    manage = true
    attach = false
  }

  assert {
    condition     = length(output.attached_guest_ids) == 0
    error_message = "manage=true with attach=false must not attach guests"
  }
}

run "attach_without_manage_stays_stub" {
  command = plan

  variables {
    manage = false
    attach = true
  }

  assert {
    condition     = length(output.attached_guest_ids) == 0
    error_message = "attach=true with manage=false must not attach guests"
  }
}

run "live_attach_plans_both_guests" {
  command = plan

  variables {
    manage = true
    attach = true
  }

  assert {
    condition     = join(",", output.attached_guest_ids) == "edge-a,edge-b"
    error_message = "manage and attach true must plan both edge guests"
  }
  assert {
    condition     = output.planned_attachments["edge-b"].phase == "live" && output.planned_attachments["edge-b"].group == "edge"
    error_message = "live attach must mark the edge group live"
  }
}

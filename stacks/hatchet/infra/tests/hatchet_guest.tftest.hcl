# Offline checks for CT-HATCHET. Plan only; providers mocked.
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
    condition     = output.attach_pinned == true
    error_message = "window 2 requests the hatchet attach by default"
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

run "live_plan_attaches_hatchet_group" {
  command = plan

  variables {
    manage = true
  }

  assert {
    condition     = output.planned_attachments.hatchet.attached == true
    error_message = "manage=true with the default attach plans the hatchet group on CT-HATCHET"
  }

  assert {
    condition     = output.planned_attachments.hatchet.group == "hatchet"
    error_message = "CT-HATCHET attaches the hatchet group only"
  }
}

run "live_plan_can_detach" {
  command = plan

  variables {
    manage               = true
    attach_hatchet_group = false
  }

  assert {
    condition     = output.planned_attachments.hatchet.attached == false
    error_message = "attach_hatchet_group=false keeps CT-HATCHET detached"
  }
}

run "rehearsal_configs_stay_on_loopback" {
  command = plan

  assert {
    condition     = startswith(output.planned_hosts.dashboard_host, "hatchet.") && startswith(output.planned_hosts.grpc_host, "hatchet-grpc.")
    error_message = "hosts are hatchet.<apex> and hatchet-grpc.<apex>"
  }

  assert {
    condition     = strcontains(output.planned_compose, "127.0.0.1:8888:8888") && strcontains(output.planned_compose, "127.0.0.1:7070:7070")
    error_message = "Hatchet ports bind to loopback only"
  }

  assert {
    condition     = strcontains(output.planned_compose, "hatchet-lite:v0.114.2@sha256:")
    error_message = "Hatchet Lite stays pinned to v0.114.2 by digest"
  }

  assert {
    condition     = !strcontains(output.planned_compose, "5432:")
    error_message = "rehearsal Postgres publishes no port"
  }

  assert {
    condition     = strcontains(output.planned_caddyfile, "reverse_proxy h2c://127.0.0.1:7070")
    error_message = "gRPC proxies over h2c to loopback"
  }
}

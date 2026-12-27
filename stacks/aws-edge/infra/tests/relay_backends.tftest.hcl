# Offline checks for relay upstream selection. Plan only; providers mocked.
# Force domain_name empty so gitignored tfvars cannot create live-like resources.
# Run: terraform init -backend=false && terraform test

mock_provider "aws" {}
mock_provider "archive" {}

variables {
  domain_name               = ""
  enable_relay              = false
  enable_cognito_federation = false
}

run "default_keeps_k8s_primary" {
  command = plan

  assert {
    condition     = join(",", output.relay_backend_hosts) == "k8s-public-gw,edge-a,edge-b"
    error_message = "default list keeps K8s first and Compose hosts as backups"
  }
}

run "empty_list_falls_back_to_single_host" {
  command = plan

  variables {
    relay_backend_hosts = []
    relay_backend_host  = "k8s-public-gw"
  }

  assert {
    condition     = join(",", output.relay_backend_hosts) == "k8s-public-gw"
    error_message = "empty relay_backend_hosts falls back to relay_backend_host"
  }
}

run "custom_single_host_override_wins" {
  command = plan

  variables {
    relay_backend_host = "legacy-gw"
  }

  assert {
    condition     = join(",", output.relay_backend_hosts) == "legacy-gw"
    error_message = "custom relay_backend_host keeps working while the list is still the default"
  }
}

run "explicit_list_wins" {
  command = plan

  variables {
    relay_backend_host  = "legacy-gw"
    relay_backend_hosts = ["edge-b", "edge-a"]
  }

  assert {
    condition     = join(",", output.relay_backend_hosts) == "edge-b,edge-a"
    error_message = "an explicit relay_backend_hosts list is the flip/override path"
  }
}

run "userdata_keeps_unresolved_magicdns_backends" {
  command = plan

  assert {
    condition = (
      strcontains(file("${path.module}/templates/relay-userdata.sh.tftpl"), "init-addr none")
      && strcontains(file("${path.module}/templates/relay-userdata.sh.tftpl"), "papita-relay-wait-magicdns.sh")
      && strcontains(file("${path.module}/templates/relay-userdata.sh.tftpl"), "tailscale ip -4")
      && strcontains(file("${path.module}/templates/relay-userdata.sh.tftpl"), "papita-relay-write-haproxy.sh")
    )
    error_message = "relay user_data must pin Tailscale IPv4 backends and keep unresolved names enabled"
  }
}

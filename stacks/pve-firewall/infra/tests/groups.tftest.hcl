# Offline checks for the P1 security groups. Plan only; providers mocked.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  manage           = false
  use_fixture      = true
  use_remote_state = false
}

run "hatchet_group_is_443_from_named_sources_only" {
  command = plan

  assert {
    condition     = contains(keys(output.planned_groups), "hatchet")
    error_message = "pve-firewall defines the hatchet group"
  }

  assert {
    condition     = alltrue([for rule in output.planned_groups.hatchet.rules : rule.type == "in" && rule.proto == "tcp" && rule.dport == "443"])
    error_message = "the hatchet group only accepts TCP 443 in"
  }

  assert {
    condition     = !contains([for rule in output.planned_groups.hatchet.rules : rule.source], module.cluster_facts.network.lan_cidr)
    error_message = "the hatchet group never accepts 443 from the whole LAN"
  }

  assert {
    condition     = length(output.planned_groups.hatchet.rules) == 4
    error_message = "hatchet sources are K8s nodes, the Compose band, the tailnet and the subnet routers"
  }

  assert {
    condition = anytrue([
      for rule in output.planned_groups.hatchet.rules :
      contains(split(",", rule.source), module.cluster_facts.network.lan_gateway) && length(split(",", rule.source)) >= 2
    ])
    error_message = "tailnet admins reach hatchet through the gateway and the backup subnet router"
  }
}

run "stateful_group_drops_443" {
  command = plan

  assert {
    condition     = alltrue([for rule in output.planned_groups.stateful.rules : rule.dport != "443"])
    error_message = "stateful (CT-PG) no longer opens 443"
  }
}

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
    condition = alltrue([
      for rule in output.planned_groups.hatchet.rules :
      rule.type == "in" && rule.proto == "tcp" && (rule.dport == "443" || (rule.dport == "9100" && rule.source == "172.16.20.11"))
    ])
    error_message = "the hatchet group only accepts TCP 443 in, plus node-exporter from CT-MON"
  }

  assert {
    condition     = !contains([for rule in output.planned_groups.hatchet.rules : rule.source], module.cluster_facts.network.lan_cidr)
    error_message = "the hatchet group never accepts 443 from the whole LAN"
  }

  assert {
    condition     = length([for rule in output.planned_groups.hatchet.rules : rule if rule.dport == "443"]) == 4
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

run "compose_groups_allow_ct_mon_scrape_only" {
  command = plan

  assert {
    condition = alltrue([
      for group in ["edge", "app", "hatchet"] :
      length([for rule in output.planned_groups[group].rules : rule if rule.dport == "9100"]) == 1
    ])
    error_message = "edge, app and hatchet each open node-exporter exactly once"
  }

  assert {
    condition = alltrue(flatten([
      for group in ["edge", "app", "hatchet"] : [
        for rule in output.planned_groups[group].rules : rule.source == "172.16.20.11" if rule.dport == "9100"
      ]
    ]))
    error_message = "node-exporter is reachable from CT-MON only"
  }
}

run "stateful_group_drops_443" {
  command = plan

  assert {
    condition     = alltrue([for rule in output.planned_groups.stateful.rules : rule.dport != "443"])
    error_message = "stateful (CT-PG) no longer opens 443"
  }
}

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
      rule.proto == "tcp" && (rule.dport == "443" || (rule.dport == "9100" && rule.source == "172.16.20.11"))
      if rule.type == "in"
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
      if rule.type == "in" && rule.source != null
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

run "app_group_allows_runner_ssh_and_edge_ports_only" {
  command = plan

  assert {
    condition = length([
      for rule in output.planned_groups.app.rules :
      rule if rule.type == "in" && rule.proto == "tcp" && rule.dport == "22" && strcontains(rule.source, "10.20.10.12")
    ]) == 1
    error_message = "app group accepts TCP 22 from CT-RUNNER (vnrunner 10.20.10.12)"
  }

  assert {
    condition = alltrue([
      for port in ["3000", "8000"] :
      length([
        for rule in output.planned_groups.app.rules :
        rule if rule.type == "in" && rule.proto == "tcp" && rule.dport == port && length(split(",", rule.source)) >= 2
      ]) == 1
    ])
    error_message = "app group accepts TCP 3000 and 8000 from edge-a/edge-b only"
  }

  assert {
    condition = alltrue([
      for rule in output.planned_groups.app.rules :
      rule.source != module.cluster_facts.network.lan_cidr if rule.type == "in"
    ])
    error_message = "app group never accepts inbound traffic from the whole LAN"
  }
}

run "piggies_db_group_is_5432_from_piggies_prod_only" {
  command = plan

  assert {
    condition = length([
      for rule in output.planned_groups["piggies-db"].rules :
      rule if rule.type == "in" && rule.proto == "tcp" && rule.dport == "5432" && rule.source == "172.16.20.64,10.20.20.64"
    ]) == 1
    error_message = "piggies-db group must accept TCP 5432 strictly from CT-264 (172.16.20.64,10.20.20.64)"
  }

  assert {
    condition = alltrue([
      for rule in output.planned_groups["piggies-db"].rules :
      rule.source == "172.16.20.64,10.20.20.64" if rule.dport == "5432"
    ])
    error_message = "no other source may reach port 5432 on piggies-db"
  }

  assert {
    condition = alltrue([
      for rule in output.planned_groups.stateful.rules :
      rule.source != "172.16.0.0/16"
    ])
    error_message = "stateful group must not allow the entire /16 LAN"
  }
}

run "non_runner_groups_block_infra_underlay_egress" {
  command = plan

  assert {
    condition = alltrue([
      for group in ["edge", "app", "stateful", "piggies-db", "hatchet", "kev-lab"] :
      length([
        for rule in output.planned_groups[group].rules :
        rule if rule.type == "out" && rule.action == "DROP" && strcontains(coalesce(rule.dest, ""), "172.16.0.236")
      ]) == 1
    ])
    error_message = "Every non-runner guest group must drop outbound traffic to cluster infra underlay (PVE, QDevice, TrueNAS)"
  }
}

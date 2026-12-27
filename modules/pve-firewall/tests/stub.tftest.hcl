# Offline tests: stub creates no live firewall objects; manage=true plans groups only.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

run "defaults_are_stub_groups" {
  command = plan

  assert {
    condition     = join(",", output.group_names) == "app,edge,monitor,runner,stateful"
    error_message = "default groups must be app, edge, monitor, runner, stateful"
  }
  assert {
    condition     = output.planned_groups["app"].phase == "stub" && output.planned_groups["app"].managed == false
    error_message = "default manage=false must stay a stub"
  }
  assert {
    condition     = length(output.managed_group_names) == 0
    error_message = "manage=false must create no security groups"
  }
}

run "live_manage_plans_unattached_groups" {
  command = plan

  variables {
    manage = true
  }

  assert {
    condition     = join(",", output.managed_group_names) == "app,edge,monitor,runner,stateful"
    error_message = "manage=true must plan the five cluster security groups"
  }
  assert {
    condition     = output.planned_groups["edge"].phase == "live" && output.planned_groups["edge"].managed == true
    error_message = "manage=true must mark groups live"
  }
}

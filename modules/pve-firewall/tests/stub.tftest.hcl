# Offline tests: H1 stub creates no live firewall objects.
# Run: terraform init -backend=false && terraform test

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
}

run "rejects_live_manage" {
  command = plan

  variables {
    manage = true
  }

  expect_failures = [check.h1_stub_only]
}

# Offline tests: H1 stub creates no live ACL objects and never outputs token secrets.
# Run: terraform init -backend=false && terraform test

run "defaults_are_stub_prod_access" {
  command = plan

  assert {
    condition     = output.planned_access["prod"].phase == "stub"
    error_message = "default manage=false must stay a stub"
  }
  assert {
    condition     = output.planned_access["prod"].token_id == "compose-prod"
    error_message = "stub records the API token id only"
  }
}

run "rejects_live_manage" {
  command = plan

  variables {
    manage = true
  }

  expect_failures = [check.h1_stub_only]
}

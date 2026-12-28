# Offline check for the CT-HATCHET DNS-01 scope. Plan only; providers mocked.
# Run: terraform init -backend=false && terraform test

mock_provider "aws" {}
mock_provider "archive" {}

variables {
  domain_name               = ""
  enable_relay              = false
  enable_cognito_federation = false
}

run "scaffold_creates_no_hatchet_user" {
  command = plan

  assert {
    condition     = length(output.caddy_dns01_hatchet_names) == 0
    error_message = "empty domain_name manages no CT-HATCHET DNS-01 scope"
  }
}

run "scope_is_hatchet_challenges_only" {
  command = plan

  variables {
    domain_name          = "example.com"
    origin_verify_secret = join("-", ["offline", "test", "only", "origin", "verify", "fixture"])
  }

  assert {
    condition = (
      output.caddy_dns01_hatchet_names == tolist([
        "_acme-challenge.hatchet.example.com",
        "_acme-challenge.hatchet-grpc.example.com",
      ])
    )
    error_message = "CT-HATCHET DNS-01 may change only its two challenge names"
  }

  assert {
    condition     = !contains(output.caddy_dns01_hatchet_names, "_acme-challenge.example.com")
    error_message = "CT-HATCHET DNS-01 must not reach the apex wildcard challenge"
  }
}

run "policy_condition_is_txt_only_on_hatchet_names" {
  command = plan

  variables {
    domain_name          = "example.com"
    origin_verify_secret = join("-", ["offline", "test", "only", "origin", "verify", "fixture"])
  }

  assert {
    condition     = aws_iam_user.caddy_dns01_hatchet[0].name == "papita-caddy-dns01-hatchet"
    error_message = "CT-HATCHET DNS-01 uses its own IAM user"
  }

  assert {
    condition     = local.caddy_dns01_hatchet_change_condition["ForAllValues:StringEquals"]["route53:ChangeResourceRecordSetsRecordTypes"] == ["TXT"]
    error_message = "CT-HATCHET DNS-01 may change TXT records only"
  }

  assert {
    condition = (
      local.caddy_dns01_hatchet_change_condition["ForAllValues:StringEquals"]["route53:ChangeResourceRecordSetsNormalizedRecordNames"] == tolist([
        "_acme-challenge.hatchet.example.com",
        "_acme-challenge.hatchet-grpc.example.com",
      ])
    )
    error_message = "the policy condition lists only the two hatchet challenge names"
  }
}

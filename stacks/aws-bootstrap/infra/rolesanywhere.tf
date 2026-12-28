# IAM Roles Anywhere for Compose guests (replaces static AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY).
# Uses an external Root CA (source_type = "CERTIFICATE_BUNDLE", $0/mo — NOT AWS Private CA).
# Opt-in: stays inactive (count/for_each empty) until var.rolesanywhere_ca_cert_pem is set.
# Note: keep existing aws_iam_user.ssm_sync resources in ssm_sync.tf until all guests migrate.

locals {
  rolesanywhere_enabled = trimspace(var.rolesanywhere_ca_cert_pem) != ""
  rolesanywhere_principals = local.rolesanywhere_enabled ? {
    for key, principal in local.ssm_sync_principals : key => merge(principal, {
      # Certificate Subject CN must match this exact value for trust policy condition.
      cert_cn = principal.user_name
    })
  } : {}
}

resource "aws_rolesanywhere_trust_anchor" "compose_guests" {
  count = local.rolesanywhere_enabled ? 1 : 0

  name    = "papita-compose-guests-ca"
  enabled = true

  source {
    source_type = "CERTIFICATE_BUNDLE"

    source_data {
      x509_certificate_data = var.rolesanywhere_ca_cert_pem
    }
  }

  tags = {
    "papita:purpose" = "compose-ssm-sync"
    "papita:auth"    = "rolesanywhere"
  }
}

data "aws_iam_policy_document" "ssm_sync_rolesanywhere_trust" {
  for_each = local.rolesanywhere_principals

  statement {
    sid    = "AllowRolesAnywhereAssumeScopedByCertCN"
    effect = "Allow"

    principals {
      type        = "Service"
      identifiers = ["rolesanywhere.amazonaws.com"]
    }

    actions = [
      "sts:AssumeRole",
      "sts:TagSession",
      "sts:SetSourceIdentity",
    ]

    condition {
      test     = "ArnEquals"
      variable = "aws:SourceArn"
      values   = [aws_rolesanywhere_trust_anchor.compose_guests[0].arn]
    }

    condition {
      test     = "StringEquals"
      variable = "aws:PrincipalTag/x509Subject/CN"
      values   = [each.value.cert_cn]
    }
  }
}

resource "aws_iam_role" "ssm_sync_ra" {
  for_each = local.rolesanywhere_principals

  name                 = "${each.value.user_name}-ra"
  path                 = "/"
  assume_role_policy   = data.aws_iam_policy_document.ssm_sync_rolesanywhere_trust[each.key].json
  permissions_boundary = aws_iam_policy.boundary.arn
  max_session_duration = 3600

  tags = {
    "papita:purpose" = "compose-ssm-sync"
    "papita:scope"   = each.key
    "papita:auth"    = "rolesanywhere"
  }
}

resource "aws_iam_role_policy" "ssm_sync_ra" {
  for_each = local.rolesanywhere_principals

  name   = "${each.value.user_name}-ssm-read"
  role   = aws_iam_role.ssm_sync_ra[each.key].id
  policy = data.aws_iam_policy_document.ssm_sync[each.key].json
}

resource "aws_rolesanywhere_profile" "ssm_sync_ra" {
  for_each = local.rolesanywhere_principals

  name             = "${each.value.user_name}-profile"
  enabled          = true
  role_arns        = [aws_iam_role.ssm_sync_ra[each.key].arn]
  duration_seconds = 3600

  tags = {
    "papita:purpose" = "compose-ssm-sync"
    "papita:scope"   = each.key
    "papita:auth"    = "rolesanywhere"
  }
}

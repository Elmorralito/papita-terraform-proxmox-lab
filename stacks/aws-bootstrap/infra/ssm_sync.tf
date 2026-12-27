# Compose guest secret-sync principals. Access keys are created out of band
# (no aws_iam_access_key) and seeded as 0400 files on the guests. Never output
# keys. Each user can read only its own SSM prefixes.

locals {
  ssm_sync_principals = {
    piggies_prod = {
      user_name = "papita-ssm-sync-piggies-prod"
      prefixes  = ["papita/lab/piggies/prod"]
    }
    save_ma_money_prod = {
      user_name = "papita-ssm-sync-smm-prod"
      prefixes  = ["papita/lab/save-ma-money/prod"]
    }
    hatchet_prod = {
      user_name = "papita-ssm-sync-hatchet-prod"
      prefixes  = ["papita/lab/hatchet/prod"]
    }
    edge_prod = {
      user_name = "papita-ssm-sync-edge-prod"
      prefixes  = ["papita/lab/edge", "papita/lab/tailscale"]
    }
  }
}

resource "aws_iam_user" "ssm_sync" {
  for_each = local.ssm_sync_principals

  name = each.value.user_name
  path = "/"

  permissions_boundary = aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "compose-ssm-sync"
    "papita:scope"   = each.key
  }
}

data "aws_iam_policy_document" "ssm_sync" {
  for_each = local.ssm_sync_principals

  statement {
    sid    = "ReadScopedSsm"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
    ]
    resources = flatten([
      for prefix in each.value.prefixes : [
        "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/${prefix}",
        "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/${prefix}/*",
      ]
    ])
  }

  statement {
    sid       = "DecryptSsmSecureString"
    effect    = "Allow"
    actions   = ["kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
  }
}

resource "aws_iam_user_policy" "ssm_sync" {
  for_each = local.ssm_sync_principals

  name   = "${each.value.user_name}-ssm-read"
  user   = aws_iam_user.ssm_sync[each.key].name
  policy = data.aws_iam_policy_document.ssm_sync[each.key].json
}

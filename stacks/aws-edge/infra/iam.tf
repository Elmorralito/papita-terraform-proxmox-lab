# cert-manager DNS-01 credentials. Access key is created out of band (no aws_iam_access_key).
resource "aws_iam_user" "certmanager" {
  count = local.enabled ? 1 : 0

  name = "papita-certmanager"
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "cert-manager-dns01"
  }
}

data "aws_iam_policy" "boundary" {
  name = "papita-boundary"
}

resource "aws_iam_user_policy" "certmanager" {
  count = local.enabled ? 1 : 0

  name = "papita-certmanager-route53"
  user = aws_iam_user.certmanager[0].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ChangeThisZoneOnly"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = [aws_route53_zone.public[0].arn]
        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["_acme-challenge.${local.apex}"]
            "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
          }
        }
      },
      {
        Sid      = "ListZones"
        Effect   = "Allow"
        Action   = ["route53:ListHostedZones", "route53:ListHostedZonesByName", "route53:GetChange"]
        Resource = ["*"]
      },
      {
        Sid      = "ListRecords"
        Effect   = "Allow"
        Action   = ["route53:ListResourceRecordSets"]
        Resource = [aws_route53_zone.public[0].arn]
      }
    ]
  })
}

# Caddy DNS-01 on edge-gw. Same TXT _acme-challenge scope as cert-manager, separate
# user so the K8s key is not copied onto the Compose guest. Access key out of band.
resource "aws_iam_user" "caddy_dns01" {
  count = local.enabled ? 1 : 0

  name = "papita-caddy-dns01"
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "caddy-dns01"
  }
}

resource "aws_iam_user_policy" "caddy_dns01" {
  count = local.enabled ? 1 : 0

  name = "papita-caddy-dns01-route53"
  user = aws_iam_user.caddy_dns01[0].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid      = "ChangeThisZoneOnly"
        Effect   = "Allow"
        Action   = ["route53:ChangeResourceRecordSets"]
        Resource = [aws_route53_zone.public[0].arn]
        Condition = {
          "ForAllValues:StringEquals" = {
            "route53:ChangeResourceRecordSetsNormalizedRecordNames" = ["_acme-challenge.${local.apex}"]
            "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
          }
        }
      },
      {
        Sid      = "ListZones"
        Effect   = "Allow"
        Action   = ["route53:ListHostedZones", "route53:ListHostedZonesByName", "route53:GetChange"]
        Resource = ["*"]
      },
      {
        Sid      = "ListRecords"
        Effect   = "Allow"
        Action   = ["route53:ListResourceRecordSets"]
        Resource = [aws_route53_zone.public[0].arn]
      }
    ]
  })
}

# Caddy DNS-01 on CT-HATCHET. TXT only, and only the two hatchet challenge names, so a
# leaked guest key cannot issue the apex wildcard. Access key out of band.
locals {
  caddy_dns01_hatchet_names = local.enabled ? [
    "_acme-challenge.hatchet.${local.apex}",
    "_acme-challenge.hatchet-grpc.${local.apex}",
  ] : []
  caddy_dns01_hatchet_change_condition = {
    "ForAllValues:StringEquals" = {
      "route53:ChangeResourceRecordSetsNormalizedRecordNames" = local.caddy_dns01_hatchet_names
      "route53:ChangeResourceRecordSetsRecordTypes"           = ["TXT"]
    }
  }
}

resource "aws_iam_user" "caddy_dns01_hatchet" {
  count = local.enabled ? 1 : 0

  name = "papita-caddy-dns01-hatchet"
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "caddy-dns01"
    "papita:scope"   = "hatchet"
  }
}

resource "aws_iam_user_policy" "caddy_dns01_hatchet" {
  count = local.enabled ? 1 : 0

  name = "papita-caddy-dns01-hatchet-route53"
  user = aws_iam_user.caddy_dns01_hatchet[0].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid       = "ChangeHatchetChallengesOnly"
        Effect    = "Allow"
        Action    = ["route53:ChangeResourceRecordSets"]
        Resource  = [aws_route53_zone.public[0].arn]
        Condition = local.caddy_dns01_hatchet_change_condition
      },
      {
        Sid      = "ListZones"
        Effect   = "Allow"
        Action   = ["route53:ListHostedZones", "route53:ListHostedZonesByName", "route53:GetChange"]
        Resource = ["*"]
      },
      {
        Sid      = "ListRecords"
        Effect   = "Allow"
        Action   = ["route53:ListResourceRecordSets"]
        Resource = [aws_route53_zone.public[0].arn]
      }
    ]
  })
}

# Platform invite principal (Piggies doc §9 Q4) — least-privilege Cognito admin APIs.
# Access keys are created out of band; never attach these actions to the app Deployment role.
resource "aws_iam_user" "cognito_invite" {
  count = local.enabled ? 1 : 0

  name = "papita-cognito-invite"
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "cognito-platform-invite"
  }
}

resource "aws_iam_user_policy" "cognito_invite" {
  count = local.enabled ? 1 : 0

  name = "papita-cognito-invite-pool"
  user = aws_iam_user.cognito_invite[0].name

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Sid    = "InviteAndLifecycle"
        Effect = "Allow"
        Action = [
          "cognito-idp:AdminCreateUser",
          "cognito-idp:AdminDisableUser",
          "cognito-idp:AdminEnableUser",
          "cognito-idp:AdminResetUserPassword",
          "cognito-idp:AdminGetUser",
          "cognito-idp:ListUsers",
        ]
        Resource = [aws_cognito_user_pool.edge[0].arn]
      }
    ]
  })
}

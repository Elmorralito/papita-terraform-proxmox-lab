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

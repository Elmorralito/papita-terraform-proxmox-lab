data "aws_caller_identity" "current" {}

locals {
  account_id  = data.aws_caller_identity.current.account_id
  bucket_arn  = aws_s3_bucket.state.arn
  bucket_objs = "${aws_s3_bucket.state.arn}/*"
  lab_prefixes = [
    "proxmox-lab/",
    "clients/",
    "aws-bootstrap/",
  ]
  aws_prefixes = [
    "aws-bootstrap/",
    "aws-edge/",
    "aws/",
  ]
  aws_readonly_state_prefixes = [
    "aws-edge/",
    "aws/",
  ]
}

# -----------------------------------------------------------------------------
# State bucket (imported from the existing Free-plan project bucket)
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "state" {
  bucket = var.state_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "state" {
  bucket = aws_s3_bucket.state.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "state" {
  bucket = aws_s3_bucket.state.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "state" {
  bucket = aws_s3_bucket.state.id

  rule {
    id     = "expire-noncurrent-state-versions"
    status = "Enabled"

    filter {}

    noncurrent_version_expiration {
      noncurrent_days           = var.noncurrent_version_expiration_days
      newer_noncurrent_versions = 30
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.state]
}

resource "aws_s3_bucket_policy" "state" {
  bucket = aws_s3_bucket.state.id
  policy = data.aws_iam_policy_document.state_bucket.json
}

data "aws_iam_policy_document" "state_bucket" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions = ["s3:*"]
    resources = [
      local.bucket_arn,
      local.bucket_objs,
    ]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "DenyBucketDestructiveExceptBreakGlass"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    # DeleteObjectVersion is not denied: lifecycle noncurrent expiration needs it.
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketVersioning",
    ]
    resources = [
      local.bucket_arn,
    ]
    condition {
      test     = "ArnNotLike"
      variable = "aws:PrincipalArn"
      values = [
        "arn:aws:iam::${local.account_id}:role/managed/AccountFullAccessRole",
        "arn:aws:sts::${local.account_id}:assumed-role/AccountFullAccessRole/*",
      ]
    }
  }
}

# -----------------------------------------------------------------------------
# Permissions boundary (attached to every papita-* CI user)
# -----------------------------------------------------------------------------

data "aws_iam_policy_document" "boundary" {
  statement {
    sid    = "AllowListedServices"
    effect = "Allow"
    actions = [
      "s3:*",
      "iam:Get*",
      "iam:List*",
      "iam:PassRole",
      "iam:CreateServiceLinkedRole",
      "sts:GetCallerIdentity",
      "sts:TagSession",
      "ec2:*",
      "ssm:UpdateInstanceInformation",
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
      "ssm:DescribeParameters",
      "ssmmessages:CreateControlChannel",
      "ssmmessages:CreateDataChannel",
      "ssmmessages:OpenControlChannel",
      "ssmmessages:OpenDataChannel",
      "route53:*",
      "route53domains:Get*",
      "route53domains:List*",
      "cloudfront:*",
      "acm:*",
      "cognito-idp:*",
      # GitHub→Cognito OIDC shim (aws-edge): KMS RSA sign + JWKS; Lambda log write.
      "kms:CreateKey",
      "kms:CreateAlias",
      "kms:Decrypt",
      "kms:DescribeKey",
      "kms:GetPublicKey",
      "kms:Sign",
      "kms:ScheduleKeyDeletion",
      "kms:TagResource",
      "kms:ListResourceTags",
      "kms:GetKeyPolicy",
      "kms:PutKeyPolicy",
      "kms:ListAliases",
      "kms:ListKeys",
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
      "logs:Describe*",
      "logs:List*",
      "cloudwatch:Describe*",
      "cloudwatch:Get*",
      "cloudwatch:List*",
      "tag:Get*",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "DenyIamOutsidePapita"
    effect = "Deny"
    actions = [
      "iam:Create*",
      "iam:Delete*",
      "iam:Put*",
      "iam:Update*",
      "iam:Attach*",
      "iam:Detach*",
      "iam:Add*",
      "iam:Remove*",
      "iam:Tag*",
      "iam:Untag*",
    ]
    not_resources = [
      "arn:aws:iam::${local.account_id}:role/papita-*",
      "arn:aws:iam::${local.account_id}:user/papita-*",
      "arn:aws:iam::${local.account_id}:policy/papita-*",
      "arn:aws:iam::${local.account_id}:instance-profile/papita-*",
    ]
  }

  statement {
    sid       = "DenyOrgAccountBilling"
    effect    = "Deny"
    actions   = ["organizations:*", "account:*", "billing:*", "ce:*", "budgets:*", "aws-portal:*"]
    resources = ["*"]
  }

  statement {
    sid    = "DenyCloudTrailTamper"
    effect = "Deny"
    actions = [
      "cloudtrail:StopLogging",
      "cloudtrail:DeleteTrail",
      "cloudtrail:PutEventSelectors",
      "s3:PutAccountPublicAccessBlock",
    ]
    resources = ["*"]
  }

  statement {
    sid       = "DenyOtherRegions"
    effect    = "Deny"
    actions   = ["*"]
    resources = ["*"]
    condition {
      test     = "StringNotEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region, "us-east-1"]
    }
  }
}

resource "aws_iam_policy" "boundary" {
  name        = "papita-boundary"
  description = "Permissions boundary for papita-* CI users (Free-plan bootstrap)."
  policy      = data.aws_iam_policy_document.boundary.json
}

# -----------------------------------------------------------------------------
# CI IAM users (static keys out-of-band; OIDC is denied on Free)
# -----------------------------------------------------------------------------

resource "aws_iam_user" "tf_state" {
  name = "papita-tf-state"
  path = "/"

  permissions_boundary = aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "terraform-state-lab"
  }
}

data "aws_iam_policy_document" "tf_state" {
  statement {
    sid    = "StateBucketMeta"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketVersioning",
    ]
    resources = [local.bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = [for p in distinct(concat(local.lab_prefixes, local.aws_prefixes)) : "${p}*"]
    }
  }

  statement {
    sid    = "StateObjectsLab"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = [for p in local.lab_prefixes : "${local.bucket_arn}/${p}*"]
  }

  statement {
    sid       = "StateReadAwsHubs"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = [for p in local.aws_readonly_state_prefixes : "${local.bucket_arn}/${p}*"]
  }

  statement {
    sid       = "StateLocksAwsHubs"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = [for p in local.aws_readonly_state_prefixes : "${local.bucket_arn}/${p}*.tflock"]
  }

  statement {
    sid    = "PlanReadAppObjectStorageBuckets"
    effect = "Allow"
    actions = [
      "s3:Get*",
      "s3:List*",
    ]
    resources = [
      "arn:aws:s3:::papita-piggies-docs-*",
      "arn:aws:s3:::papita-piggies-docs-*/*",
    ]
  }

  statement {
    sid    = "PlanReadAwsHubServices"
    effect = "Allow"
    actions = [
      "iam:Get*",
      "iam:List*",
      "ec2:Describe*",
      "route53:Get*",
      "route53:List*",
      "cloudfront:Get*",
      "cloudfront:List*",
      "acm:Describe*",
      "acm:Get*",
      "acm:List*",
      "cognito-idp:Describe*",
      "cognito-idp:Get*",
      "cognito-idp:List*",
      "kms:Describe*",
      "kms:Get*",
      "kms:List*",
      "lambda:Get*",
      "lambda:List*",
      "apigateway:GET",
      "ssm:GetParameter",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_user_policy" "tf_state" {
  name   = "papita-tf-state-bucket"
  user   = aws_iam_user.tf_state.name
  policy = data.aws_iam_policy_document.tf_state.json
}

# Separate managed policy: the tf_state inline policy is at the 2048-byte limit.
data "aws_iam_policy_document" "tf_state_cloud_backup_ssm" {
  statement {
    sid    = "ReadCloudBackupSsm"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/papita/lab/cloud-backup/*",
    ]
  }

  statement {
    sid       = "DecryptCloudBackupSsm"
    effect    = "Allow"
    actions   = ["kms:Decrypt"]
    resources = ["*"]
    condition {
      test     = "StringEquals"
      variable = "kms:ViaService"
      values   = ["ssm.${var.aws_region}.amazonaws.com"]
    }
    condition {
      test     = "StringLike"
      variable = "kms:EncryptionContext:PARAMETER_ARN"
      values = [
        "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/papita/lab/cloud-backup/*",
      ]
    }
  }
}

resource "aws_iam_policy" "tf_state_cloud_backup_ssm" {
  name        = "papita-tf-state-cloud-backup-ssm"
  description = "Read TrueNAS Cloud Backup inputs from SSM Parameter Store."
  policy      = data.aws_iam_policy_document.tf_state_cloud_backup_ssm.json
}

resource "aws_iam_user_policy_attachment" "tf_state_cloud_backup_ssm" {
  user       = aws_iam_user.tf_state.name
  policy_arn = aws_iam_policy.tf_state_cloud_backup_ssm.arn
}

resource "aws_iam_user" "tf_plan" {
  name = "papita-tf-plan"
  path = "/"

  permissions_boundary = aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "terraform-plan-aws"
  }
}

data "aws_iam_policy_document" "tf_plan" {
  statement {
    sid    = "StateBucketMeta"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketVersioning",
    ]
    resources = [local.bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = [for p in local.aws_prefixes : "${p}*"]
    }
  }

  statement {
    sid       = "StateRead"
    effect    = "Allow"
    actions   = ["s3:GetObject"]
    resources = [for p in local.aws_prefixes : "${local.bucket_arn}/${p}*"]
  }

  statement {
    sid       = "StateLocks"
    effect    = "Allow"
    actions   = ["s3:PutObject", "s3:DeleteObject"]
    resources = [for p in local.aws_prefixes : "${local.bucket_arn}/${p}*.tflock"]
  }

  statement {
    sid    = "ReadEdgeServices"
    effect = "Allow"
    actions = [
      "ec2:Describe*",
      "route53:Get*",
      "route53:List*",
      "cloudfront:Get*",
      "cloudfront:List*",
      "acm:Describe*",
      "acm:List*",
      "cognito-idp:Describe*",
      "cognito-idp:List*",
      "iam:GetRole",
      "iam:GetRolePolicy",
      "iam:GetPolicy",
      "iam:GetPolicyVersion",
      "iam:ListAttachedRolePolicies",
      "iam:ListRolePolicies",
      "iam:ListPolicies",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
  }
}

resource "aws_iam_user_policy" "tf_plan" {
  name   = "papita-tf-plan"
  user   = aws_iam_user.tf_plan.name
  policy = data.aws_iam_policy_document.tf_plan.json
}

resource "aws_iam_user" "tf_apply_aws" {
  name = "papita-tf-apply-aws"
  path = "/"

  permissions_boundary = aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "terraform-apply-aws-edge"
  }
}

data "aws_iam_policy_document" "tf_apply_aws" {
  statement {
    sid    = "StateBucketMeta"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:GetBucketVersioning",
    ]
    resources = [local.bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values   = [for p in local.aws_prefixes : "${p}*"]
    }
  }

  statement {
    sid    = "StateObjectsAws"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
    ]
    resources = [for p in local.aws_prefixes : "${local.bucket_arn}/${p}*"]
  }

  statement {
    sid    = "WriteEdgeServices"
    effect = "Allow"
    actions = [
      "ec2:*",
      "route53:*",
      "cloudfront:*",
      "acm:*",
      "cognito-idp:*",
      "iam:PassRole",
      "iam:CreateServiceLinkedRole",
      "iam:GetRole",
      "iam:GetInstanceProfile",
      "sts:GetCallerIdentity",
    ]
    resources = ["*"]
  }

  statement {
    sid    = "PassRelayRoleOnly"
    effect = "Deny"
    actions = [
      "iam:PassRole",
    ]
    not_resources = [
      "arn:aws:iam::${local.account_id}:role/papita-relay",
    ]
  }
}

resource "aws_iam_user_policy" "tf_apply_aws" {
  name   = "papita-tf-apply-aws"
  user   = aws_iam_user.tf_apply_aws.name
  policy = data.aws_iam_policy_document.tf_apply_aws.json
}

# -----------------------------------------------------------------------------
# External Secrets Operator (k8s-ha -> AWS SSM Parameter Store, Standard tier)
# -----------------------------------------------------------------------------

resource "aws_iam_user" "eso" {
  name = "papita-eso"
  path = "/"

  permissions_boundary = aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "external-secrets-lab"
  }
}

data "aws_iam_policy_document" "eso" {
  statement {
    sid    = "ReadPapitaLabSsm"
    effect = "Allow"
    actions = [
      "ssm:GetParameter",
      "ssm:GetParameters",
      "ssm:GetParametersByPath",
    ]
    resources = [
      "arn:aws:ssm:${var.aws_region}:${local.account_id}:parameter/papita/lab/*",
    ]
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

resource "aws_iam_user_policy" "eso" {
  name   = "papita-eso-ssm-read"
  user   = aws_iam_user.eso.name
  policy = data.aws_iam_policy_document.eso.json
}

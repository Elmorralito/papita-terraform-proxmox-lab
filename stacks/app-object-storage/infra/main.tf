data "aws_caller_identity" "current" {}

data "aws_iam_policy" "boundary" {
  name = var.boundary_policy_name
}

locals {
  account_id           = data.aws_caller_identity.current.account_id
  document_bucket_name = var.document_bucket_name != "" ? var.document_bucket_name : "papita-piggies-docs-${local.account_id}-${var.aws_region}"
  logs_bucket_name     = "${local.document_bucket_name}-access-logs"
  bucket_arn           = aws_s3_bucket.documents.arn
  bucket_objs          = "${aws_s3_bucket.documents.arn}/*"
  object_prefixes = [
    for p in var.object_key_prefixes :
    endswith(p, "/") ? p : "${p}/"
  ]
}

# -----------------------------------------------------------------------------
# App document bucket (never the TF state bucket)
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "documents" {
  bucket = local.document_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "documents" {
  bucket = aws_s3_bucket.documents.id

  versioning_configuration {
    status = "Enabled"
  }
}

# trivy:ignore:AVD-AWS-0132 SSE-S3 (AES256) with bucket key is intentional to avoid $1/mo CMK cost
resource "aws_s3_bucket_server_side_encryption_configuration" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "documents" {
  bucket = aws_s3_bucket.documents.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "documents" {
  bucket = aws_s3_bucket.documents.id

  rule {
    id     = "app-docs-multipart-and-noncurrent"
    status = "Enabled"

    filter {}

    # Current objects are deleted only by the app retention/purge job (REQ-RI-14).
    noncurrent_version_expiration {
      noncurrent_days = var.noncurrent_version_expiration_days
    }

    abort_incomplete_multipart_upload {
      days_after_initiation = 7
    }
  }

  depends_on = [aws_s3_bucket_versioning.documents]
}

# -----------------------------------------------------------------------------
# Optional server access logging (sibling bucket)
# -----------------------------------------------------------------------------

resource "aws_s3_bucket" "documents_logs" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = local.logs_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_public_access_block" "documents_logs" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = aws_s3_bucket.documents_logs[0].id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "documents_logs" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = aws_s3_bucket.documents_logs[0].id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "documents_logs" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = aws_s3_bucket.documents_logs[0].id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

data "aws_iam_policy_document" "documents_logs" {
  count = var.enable_access_logging ? 1 : 0

  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions = ["s3:*"]
    resources = [
      aws_s3_bucket.documents_logs[0].arn,
      "${aws_s3_bucket.documents_logs[0].arn}/*",
    ]
    condition {
      test     = "Bool"
      variable = "aws:SecureTransport"
      values   = ["false"]
    }
  }

  statement {
    sid    = "S3ServerAccessLogs"
    effect = "Allow"
    principals {
      type        = "Service"
      identifiers = ["logging.s3.amazonaws.com"]
    }
    actions   = ["s3:PutObject"]
    resources = ["${aws_s3_bucket.documents_logs[0].arn}/s3-access/*"]
    condition {
      test     = "ArnLike"
      variable = "aws:SourceArn"
      values   = [aws_s3_bucket.documents.arn]
    }
    condition {
      test     = "StringEquals"
      variable = "aws:SourceAccount"
      values   = [local.account_id]
    }
  }
}

resource "aws_s3_bucket_policy" "documents_logs" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = aws_s3_bucket.documents_logs[0].id
  policy = data.aws_iam_policy_document.documents_logs[0].json
}

resource "aws_s3_bucket_logging" "documents" {
  count  = var.enable_access_logging ? 1 : 0
  bucket = aws_s3_bucket.documents.id

  target_bucket = aws_s3_bucket.documents_logs[0].id
  target_prefix = "s3-access/"

  depends_on = [aws_s3_bucket_policy.documents_logs]
}

data "aws_iam_policy_document" "documents_bucket" {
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
    # DeleteObjectVersion is not denied: lifecycle noncurrent expiration + app purge need it.
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketVersioning",
      "s3:PutBucketPublicAccessBlock",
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

resource "aws_s3_bucket_policy" "documents" {
  bucket = aws_s3_bucket.documents.id
  policy = data.aws_iam_policy_document.documents_bucket.json
}

# -----------------------------------------------------------------------------
# Least-privilege app principal (keys out-of-band)
# -----------------------------------------------------------------------------

resource "aws_iam_user" "app_docs" {
  name = var.app_iam_user_name
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "piggies-document-store"
  }
}

data "aws_iam_policy_document" "app_docs" {
  statement {
    sid    = "ListBucketUnderPrefix"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
    ]
    resources = [local.bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values = concat(
        local.object_prefixes,
        [for p in local.object_prefixes : "${p}*"],
      )
    }
  }

  statement {
    sid    = "ObjectReadDeleteUnderPrefix"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:DeleteObject",
      "s3:DeleteObjectVersion",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = [for p in local.object_prefixes : "${local.bucket_arn}/${p}*"]
  }

  statement {
    sid    = "ObjectPutSseS3UnderPrefix"
    effect = "Allow"
    actions = [
      "s3:PutObject",
    ]
    resources = [for p in local.object_prefixes : "${local.bucket_arn}/${p}*"]
    condition {
      test     = "StringEquals"
      variable = "s3:x-amz-server-side-encryption"
      values   = ["AES256"]
    }
  }

  statement {
    sid    = "ListVersionsUnderPrefix"
    effect = "Allow"
    actions = [
      "s3:ListBucketVersions",
    ]
    resources = [local.bucket_arn]
    condition {
      test     = "StringLike"
      variable = "s3:prefix"
      values = concat(
        local.object_prefixes,
        [for p in local.object_prefixes : "${p}*"],
      )
    }
  }
}

resource "aws_iam_user_policy" "app_docs" {
  name   = "papita-piggies-docs-objects"
  user   = aws_iam_user.app_docs.name
  policy = data.aws_iam_policy_document.app_docs.json
}

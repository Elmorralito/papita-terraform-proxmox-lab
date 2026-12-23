# Off-box copies of the TrueNAS config export and critical main_data_storage
# snapshots, written by TrueNAS Cloud Backup (restic). Separate from the
# application document bucket and from Terraform state. The Postgres
# base-backup prefix is omitted so that task cannot write here.

locals {
  backup_bucket_name = "papita-lab-backups-${local.account_id}-${var.aws_region}"
  backup_bucket_arn  = aws_s3_bucket.backups.arn
  backup_prefixes = [
    "truenas-config/",
    "main-data-storage/",
    "main-data-storage-logs/",
    "main-data-storage-pve/",
  ]
}

resource "aws_s3_bucket" "backups" {
  bucket = local.backup_bucket_name

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_s3_bucket_versioning" "backups" {
  bucket = aws_s3_bucket.backups.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
    bucket_key_enabled = true
  }
}

resource "aws_s3_bucket_public_access_block" "backups" {
  bucket = aws_s3_bucket.backups.id

  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_ownership_controls" "backups" {
  bucket = aws_s3_bucket.backups.id

  rule {
    object_ownership = "BucketOwnerEnforced"
  }
}

resource "aws_s3_bucket_lifecycle_configuration" "backups" {
  bucket = aws_s3_bucket.backups.id

  # Current objects are retained by restic keep_last. Expiring current objects
  # by age would delete restic packs that newer snapshots still reference.
  dynamic "rule" {
    for_each = toset(local.backup_prefixes)

    content {
      id     = "${trimsuffix(rule.value, "/")}-noncurrent"
      status = "Enabled"

      filter {
        prefix = rule.value
      }

      noncurrent_version_expiration {
        noncurrent_days = 30
      }

      abort_incomplete_multipart_upload {
        days_after_initiation = 7
      }
    }
  }

  depends_on = [aws_s3_bucket_versioning.backups]
}

data "aws_iam_policy_document" "backups_bucket" {
  statement {
    sid    = "DenyInsecureTransport"
    effect = "Deny"
    principals {
      type        = "*"
      identifiers = ["*"]
    }
    actions = ["s3:*"]
    resources = [
      local.backup_bucket_arn,
      "${local.backup_bucket_arn}/*",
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
    actions = [
      "s3:DeleteBucket",
      "s3:PutBucketVersioning",
      "s3:PutBucketPublicAccessBlock",
    ]
    resources = [local.backup_bucket_arn]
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

resource "aws_s3_bucket_policy" "backups" {
  bucket = aws_s3_bucket.backups.id
  policy = data.aws_iam_policy_document.backups_bucket.json
}

resource "aws_iam_user" "backup_writer" {
  name = "papita-lab-backup-writer"
  path = "/"

  permissions_boundary = data.aws_iam_policy.boundary.arn

  tags = {
    "papita:purpose" = "lab-cloud-backup"
  }
}

data "aws_iam_policy_document" "backup_writer" {
  # TrueNAS Cloud Backup lists buckets before it opens the configured bucket.
  # ListAllMyBuckets cannot be scoped to one bucket ARN.
  statement {
    sid       = "ListAccountBuckets"
    effect    = "Allow"
    actions   = ["s3:ListAllMyBuckets"]
    resources = ["*"]
  }

  statement {
    sid    = "ListBackupBucket"
    effect = "Allow"
    actions = [
      "s3:ListBucket",
      "s3:GetBucketLocation",
      "s3:ListBucketMultipartUploads",
    ]
    resources = [local.backup_bucket_arn]
  }

  # DeleteObject lets restic prune. DeleteObjectVersion stays denied, so a
  # pruned or overwritten object remains recoverable for the noncurrent window.
  statement {
    sid    = "BackupObjects"
    effect = "Allow"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = [for prefix in local.backup_prefixes : "${local.backup_bucket_arn}/${prefix}*"]
  }
}

resource "aws_iam_user_policy" "backup_writer" {
  name   = "papita-lab-backup-writer-objects"
  user   = aws_iam_user.backup_writer.name
  policy = data.aws_iam_policy_document.backup_writer.json
}

output "backup_bucket_name" {
  description = "Private S3 bucket for TrueNAS config export and critical snapshot copies."
  value       = aws_s3_bucket.backups.id
}

output "backup_writer_arn" {
  description = "IAM user for TrueNAS Cloud Backup of config export and critical snapshots. Keys are created out of band."
  value       = aws_iam_user.backup_writer.arn
}

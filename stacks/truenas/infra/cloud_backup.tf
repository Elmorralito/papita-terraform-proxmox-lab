# TrueNAS Cloud Backup of the weekly system configuration export only.
# Dataset snapshots, logs, Postgres base-backup archives, USB media, k8s-csi,
# and core-components stay out of this off-site copy. Local ZFS snapshots and
# USB replication are unchanged.
# The task stays disabled until the Terraformer job can read the backup-writer
# key and the restic repository password from SSM Parameter Store.
# TrueNAS Cloud Backup also needs s3:ListAllMyBuckets on that writer.
# Secrets are write-only and are not stored in Terraform state.

variable "cloud_backup_enabled" {
  type        = bool
  description = "Create the TrueNAS Cloud Backup tasks. Enable only after the S3 backup bucket and backup-writer key exist."
  default     = false
}

variable "cloud_backup_bucket" {
  type        = string
  description = "S3 bucket for TrueNAS Cloud Backup. Output backup_bucket_name from stacks/app-object-storage."
  default     = ""
}

variable "cloud_backup_region" {
  type        = string
  description = "Region of the S3 backup bucket."
  default     = "us-east-2"
}

variable "cloud_backup_s3_access_key_id" {
  type        = string
  description = "Access key id for papita-lab-backup-writer. Never commit this value."
  sensitive   = true
  ephemeral   = true
  default     = ""
}

variable "cloud_backup_s3_secret_access_key" {
  type        = string
  description = "Secret access key for papita-lab-backup-writer. Never commit this value."
  sensitive   = true
  ephemeral   = true
  default     = ""
}

variable "cloud_backup_restic_password" {
  type        = string
  description = "Restic repository password for TrueNAS Cloud Backup. Never commit this value."
  sensitive   = true
  ephemeral   = true
  default     = ""
}

variable "cloud_backup_secret_version" {
  type        = number
  description = "Bump to resend the write-only cloud backup secrets."
  default     = 1
}

locals {
  cloud_backup_count = var.adopt && var.cloud_backup_enabled ? 1 : 0

  cloud_backup_tasks = local.cloud_backup_count == 1 ? {
    config = {
      description = "papita-truenas-config-s3"
      path        = truenas_dataset.config_export[0].mountpoint
      folder      = "truenas-config"
      exclude     = []
      keep_last   = 8
      hour        = "4"
      minute      = "30"
      dow         = "sun"
    }
  } : {}
}

resource "truenas_dataset" "config_export" {
  count = var.adopt ? 1 : 0

  name = "main_data_storage/config-export"

  lifecycle {
    prevent_destroy = true
  }
}

# PR 174 apply destroyed the snapshot tasks and staging cron, then TrueNAS
# refused to delete this non-empty dataset. Record force_destroy first.
# A later change removes the resource.
resource "truenas_dataset" "cloud_snapshot_main" {
  count = var.adopt ? 1 : 0

  name          = "main_data_storage/cloud-snapshot-main"
  force_destroy = true
}

resource "truenas_cronjob" "config_export" {
  count = var.adopt ? 1 : 0

  description = "Write a weekly TrueNAS config tar with the password secret seed"
  command = join(" ", [
    "set -eu;",
    "dest=${truenas_dataset.config_export[0].mountpoint};",
    "mkdir -p \"$dest\";",
    "chmod 700 \"$dest\";",
    "tmp=$(mktemp -d);",
    "sqlite3 /data/freenas-v1.db \".backup '$tmp/freenas-v1.db'\";",
    "cp /data/pwenc_secret \"$tmp/pwenc_secret\";",
    "chmod 600 \"$tmp/freenas-v1.db\" \"$tmp/pwenc_secret\";",
    "tar -C \"$tmp\" -cf \"$dest/truenas-config-$(date -u +%Y%m%dT%H%M%SZ).tar\" freenas-v1.db pwenc_secret;",
    "chmod 600 \"$dest\"/truenas-config-*.tar;",
    "find \"$dest\" -type f -name 'truenas-config-*.tar' -mtime +56 -delete;",
    "rm -rf \"$tmp\"",
  ])
  user    = "root"
  enabled = true
  stdout  = true
  stderr  = true

  schedule = {
    minute = "40"
    hour   = "2"
    dom    = "*"
    month  = "*"
    dow    = "sun"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_cloudsync_credentials" "backup_s3" {
  count = local.cloud_backup_count

  name = "papita-lab-backup-writer"
  provider_config = jsonencode({
    type   = "S3"
    region = var.cloud_backup_region
  })
  provider_secrets_wo = jsonencode({
    access_key_id     = var.cloud_backup_s3_access_key_id
    secret_access_key = var.cloud_backup_s3_secret_access_key
  })
  provider_secrets_wo_version = var.cloud_backup_secret_version

  lifecycle {
    prevent_destroy = true
    precondition {
      condition = (
        var.cloud_backup_bucket != ""
        && var.cloud_backup_s3_access_key_id != ""
        && var.cloud_backup_s3_secret_access_key != ""
        && var.cloud_backup_restic_password != ""
      )
      error_message = "TrueNAS Cloud Backup needs cloud_backup_bucket, the backup-writer S3 key, and cloud_backup_restic_password."
    }
  }
}

resource "truenas_cloud_backup" "critical" {
  for_each = local.cloud_backup_tasks

  description = each.value.description
  path        = each.value.path
  credentials = truenas_cloudsync_credentials.backup_s3[0].id
  attributes = jsonencode({
    bucket     = var.cloud_backup_bucket
    folder     = each.value.folder
    region     = var.cloud_backup_region
    encryption = "AES256"
  })
  exclude             = each.value.exclude
  keep_last           = each.value.keep_last
  snapshot            = true
  enabled             = true
  password_wo         = var.cloud_backup_restic_password
  password_wo_version = var.cloud_backup_secret_version

  schedule = {
    minute = each.value.minute
    hour   = each.value.hour
    dom    = "*"
    month  = "*"
    dow    = each.value.dow
  }

  depends_on = [
    truenas_cronjob.config_export,
  ]

  lifecycle {
    # Allow this apply to destroy the snapshot tasks removed from for_each.
    prevent_destroy = false
  }
}

output "cloud_backup_task_id" {
  description = "TrueNAS Cloud Backup task id for the config export. Empty while cloud backup is disabled."
  value       = { for key, task in truenas_cloud_backup.critical : key => task.id }
}

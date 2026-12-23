# TrueNAS Cloud Backup of the system configuration export and of snapshots of
# the critical main_data_storage datasets. Postgres base-backup archives, USB
# media, k8s-csi, and core-components stay out of this off-site copy.
# The tasks stay disabled until the Terraformer job can read the backup-writer
# key and the restic repository password from SSM Parameter Store.
# TrueNAS Cloud Backup also needs s3:ListAllMyBuckets on that writer.
# Secrets are write-only and are not stored in Terraform state.
#
# Stock TrueNAS rejects snapshot=true on a dataset that has children, so the
# pool root is copied from its latest periodic snapshot into a leaf dataset
# before the Cloud Backup task runs.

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
    main = {
      description = "papita-main-snapshot-s3"
      path        = truenas_dataset.cloud_snapshot_main[0].mountpoint
      folder      = "main-data-storage"
      exclude     = []
      keep_last   = 7
      hour        = "4"
      minute      = "0"
      dow         = "*"
    }
    logs = {
      description = "papita-logs-snapshot-s3"
      path        = truenas_dataset.child["logs"].mountpoint
      folder      = "main-data-storage-logs"
      exclude     = ["dump/pg-basebackup", "dump/pg-basebackup/**", "*.partial"]
      keep_last   = 7
      hour        = "4"
      minute      = "0"
      dow         = "*"
    }
    pve = {
      description = "papita-pve-snapshot-s3"
      path        = truenas_dataset.pve[0].mountpoint
      folder      = "main-data-storage-pve"
      exclude     = []
      keep_last   = 7
      hour        = "4"
      minute      = "0"
      dow         = "*"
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

resource "truenas_dataset" "cloud_snapshot_main" {
  count = var.adopt ? 1 : 0

  name = "main_data_storage/cloud-snapshot-main"

  lifecycle {
    prevent_destroy = true
  }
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

resource "truenas_cronjob" "stage_main_snapshot" {
  count = var.adopt ? 1 : 0

  description = "Copy the latest main_data_storage snapshot into the Cloud Backup leaf dataset"
  command = join(" ", [
    "set -eu;",
    "snap=$(zfs list -H -o name -s creation -t snapshot main_data_storage | awk -F@ 'END { print $2 }');",
    "test -n \"$snap\";",
    "dest=${truenas_dataset.cloud_snapshot_main[0].mountpoint};",
    "mkdir -p \"$dest\";",
    "rsync -aH --delete --numeric-ids \"${data.truenas_dataset.main_root[0].mountpoint}/.zfs/snapshot/$snap/\" \"$dest/\"",
  ])
  user    = "root"
  enabled = true
  stdout  = true
  stderr  = true

  # After the 01:15 UTC daily snapshot of main_data_storage.
  schedule = {
    minute = "15"
    hour   = "3"
    dom    = "*"
    month  = "*"
    dow    = "*"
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

# Keep the live task id. The Postgres base-backup path is replaced in place.
moved {
  from = truenas_cloud_backup.pg_basebackup[0]
  to   = truenas_cloud_backup.critical["logs"]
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
    truenas_cronjob.stage_main_snapshot,
  ]

  lifecycle {
    prevent_destroy = true
  }
}

output "cloud_backup_task_id" {
  description = "TrueNAS Cloud Backup task ids for config export and critical main_data_storage snapshots. Empty while cloud backup is disabled."
  value       = { for key, task in truenas_cloud_backup.critical : key => task.id }
}

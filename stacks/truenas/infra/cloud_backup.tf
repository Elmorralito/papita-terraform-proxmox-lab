# TrueNAS Cloud Backup of the CT 230 Postgres base backups to S3.
# The task stays disabled until the Terraformer job can read the backup-writer
# key and the restic repository password from SSM Parameter Store.
# TrueNAS Cloud Backup also needs s3:ListAllMyBuckets on that writer.
# Secrets are write-only and are not stored in Terraform state.

variable "cloud_backup_enabled" {
  type        = bool
  description = "Create the TrueNAS Cloud Backup task. Enable only after the S3 backup bucket and backup-writer key exist."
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

resource "truenas_cloud_backup" "pg_basebackup" {
  count = local.cloud_backup_count

  description = "papita-pg-basebackup-s3"
  path        = "${truenas_dataset.child["logs"].mountpoint}/dump/pg-basebackup"
  credentials = truenas_cloudsync_credentials.backup_s3[0].id
  attributes = jsonencode({
    bucket     = var.cloud_backup_bucket
    folder     = "pg-basebackup"
    region     = var.cloud_backup_region
    encryption = "AES256"
  })
  exclude             = ["*.partial"]
  keep_last           = 7
  snapshot            = true
  enabled             = true
  password_wo         = var.cloud_backup_restic_password
  password_wo_version = var.cloud_backup_secret_version

  # After the 01:15 UTC Postgres base backup.
  schedule = {
    minute = "0"
    hour   = "4"
    dom    = "*"
    month  = "*"
    dow    = "*"
  }

  lifecycle {
    prevent_destroy = true
  }
}

output "cloud_backup_task_id" {
  description = "TrueNAS Cloud Backup task id for the CT 230 base backups. Null while cloud backup is disabled."
  value       = one(truenas_cloud_backup.pg_basebackup[*].id)
}

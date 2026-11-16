variable "aws_region" {
  type        = string
  description = "Project Region (selected Region). Must be us-east-2 on the Free plan."
  default     = "us-east-2"
}

variable "state_bucket_name" {
  type        = string
  description = "Terraform state bucket name — used only to refuse accidental reuse as the document bucket."
  default     = "papita-project-tfstate-946033678981-us-east-2-an"
}

variable "document_bucket_name" {
  type        = string
  description = "Private S3 bucket for Piggies document payloads. Empty derives papita-piggies-docs-<account>-<region>. Must not be the Terraform state bucket."
  default     = ""

  validation {
    condition = (
      var.document_bucket_name == ""
      || (
        var.document_bucket_name != var.state_bucket_name
        && !startswith(var.document_bucket_name, "papita-project-tfstate-")
      )
    )
    error_message = "document_bucket_name must not be (or look like) the Terraform state bucket."
  }
}

variable "object_key_prefixes" {
  type        = list(string)
  description = "Allowed app object key prefixes (receipt ri/{tenant_id}/{bundle_id}, PO attachment po/{tenant_id}/{attachment_id})."
  default     = ["ri/", "po/"]
}

variable "app_iam_user_name" {
  type        = string
  description = "Least-privilege IAM user for the Piggies DocumentStore adapter. Keys created out-of-band."
  default     = "papita-piggies-docs"
}

variable "noncurrent_version_expiration_days" {
  type        = number
  description = "Expire noncurrent object versions after this many days (migration rollback window)."
  default     = 90
}

variable "boundary_policy_name" {
  type        = string
  description = "Existing permissions boundary from stacks/aws-bootstrap (papita-boundary)."
  default     = "papita-boundary"
}

variable "enable_access_logging" {
  type        = bool
  description = "Create a sibling access-logs bucket and enable S3 server access logging on the document bucket."
  default     = true
}

variable "aws_region" {
  type        = string
  description = "Project Region (selected Region). Must be us-east-2 on the Free plan."
  default     = "us-east-2"
}

variable "state_bucket_name" {
  type        = string
  description = "Existing Terraform state bucket to import and manage."
  default     = "papita-project-tfstate-946033678981-us-east-2-an"
}

variable "github_repo" {
  type        = string
  description = "GitHub repository (owner/name) allowed to use the CI IAM users. Documented in policies; keys are still required on Free (no OIDC)."
  default     = "Elmorralito/papita-terraform-proxmox-lab"
}

variable "noncurrent_version_expiration_days" {
  type        = number
  description = "Expire noncurrent state object versions after this many days."
  default     = 90
}

variable "rolesanywhere_ca_cert_pem" {
  type        = string
  description = "PEM-encoded external Root CA certificate bundle for IAM Roles Anywhere (CERTIFICATE_BUNDLE, $0/mo). Leave empty to keep Roles Anywhere resources disabled."
  default     = ""
}

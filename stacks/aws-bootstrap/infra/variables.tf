# Accepted by GHA-native fixture plans (atlantis_ci_plan.sh); unused in this stack.
variable "use_fixture" {
  type        = bool
  description = "CI fixture-plan flag (no effect in aws-bootstrap; required so -var=use_fixture is declared)."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "CI fixture-plan flag (no effect in aws-bootstrap; required so -var=use_remote_state is declared)."
  default     = false
}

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

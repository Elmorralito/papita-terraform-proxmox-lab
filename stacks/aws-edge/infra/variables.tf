variable "aws_region" {
  type        = string
  description = "Project selected Region. Must stay us-east-2 on the Free plan."
  default     = "us-east-2"
}

variable "domain_name" {
  type        = string
  description = "Public apex domain (bought at an external registrar). Empty = scaffold only (no edge resources)."
  default     = ""

  validation {
    condition     = var.domain_name == "" || can(regex("^[a-z0-9]([a-z0-9-]*[a-z0-9])?(\\.[a-z0-9]([a-z0-9-]*[a-z0-9])?)+$", var.domain_name))
    error_message = "domain_name must be empty or a lowercase FQDN without a trailing dot."
  }
}

variable "origin_verify_secret" {
  type        = string
  description = "Shared secret for CloudFront custom origin header X-Origin-Verify. Same value goes into the cluster origin-verify Secret."
  sensitive   = true
  default     = ""

  validation {
    condition     = var.domain_name == "" || length(var.origin_verify_secret) >= 32
    error_message = "When domain_name is set, origin_verify_secret must be at least 32 characters."
  }
}

variable "geo_restriction_locations" {
  type        = list(string)
  description = "ISO country codes allowed to reach CloudFront (whitelist). Empty disables geo restriction."
  default     = ["CO", "US"]
}

variable "app_hostnames" {
  type        = list(string)
  description = "App host labels under the apex (e.g. piggies → piggies.example.com). Used for Cognito callbacks and future aliases."
  default     = ["piggies"]
}

variable "cognito_domain_prefix" {
  type        = string
  description = "Cognito hosted UI prefix (must be globally unique). Empty derives from domain_name."
  default     = ""
}

variable "relay_instance_type" {
  type        = string
  description = "Relay instance type. On the Free account plan must be Free Tier–eligible (t4g.nano is denied). Default t3.micro (x86)."
  default     = "t3.micro"
}

variable "enable_relay" {
  type        = bool
  description = "Create the IPv6-only relay VPC and instance. Set false to bring up DNS/ACM/Cognito/CloudFront first."
  default     = true
}

variable "allowed_ssh_ipv6_cidrs" {
  type        = list(string)
  description = "Optional IPv6 CIDRs for SSH to the relay (default: none; use SSM)."
  default     = []
}

variable "relay_backend_host" {
  type        = string
  description = "Compatibility primary MagicDNS name (or 100.x IP). Used when relay_backend_hosts is empty, or when the list is still the default and this value is not k8s-public-gw."
  default     = "k8s-public-gw"

  validation {
    condition     = can(regex("^[A-Za-z0-9][A-Za-z0-9.-]*$", var.relay_backend_host))
    error_message = "relay_backend_host must be a MagicDNS label, hostname, or IPv4 address."
  }
}

variable "relay_backend_hosts" {
  type        = list(string)
  description = "Ordered HAProxy backends. The first healthy host is primary; later hosts are backups. Default keeps K8s first and adds Compose edge-a/edge-b without flipping."
  default     = ["k8s-public-gw", "edge-a", "edge-b"]

  validation {
    condition = length(var.relay_backend_hosts) == 0 || alltrue([
      for host in var.relay_backend_hosts : can(regex("^[A-Za-z0-9][A-Za-z0-9.-]*$", host))
    ])
    error_message = "relay_backend_hosts entries must be MagicDNS labels, hostnames, or IPv4 addresses."
  }

  validation {
    condition     = length(var.relay_backend_hosts) == length(distinct(var.relay_backend_hosts))
    error_message = "relay_backend_hosts must not contain duplicate hosts."
  }
}

variable "ts_auth_key" {
  type        = string
  sensitive   = true
  description = "One-off Tailscale auth key. Free-plan SCP blocks SSM; pass via gitignored tfvars or TF_VAR_ts_auth_key. Clear after join; lifecycle ignores user_data drift."
  default     = ""
}

variable "ts_advertise_tags" {
  type        = string
  description = "Comma-separated Tailscale tags for the relay (must exist in ACL tagOwners). Empty skips --advertise-tags."
  default     = "tag:aws-edge"
}

variable "enable_cognito_federation" {
  type        = bool
  description = "When true (and PreSignUp allowlist + at least one of Google/GitHub secrets are set), attach PreSignUp and enable those IdPs on the Envoy app client in the same apply. Default false — keep COGNITO-only until Lambda is confirmed on the Free plan."
  default     = false
}

variable "cognito_google_client_id" {
  type        = string
  description = "Google OAuth client ID for Cognito identity provider. Empty skips Google IdP."
  default     = ""
  sensitive   = true
}

variable "cognito_google_client_secret" {
  type        = string
  description = "Google OAuth client secret for Cognito identity provider. Never commit; pass via TF_VAR_ or gitignored tfvars."
  default     = ""
  sensitive   = true
}

variable "cognito_github_client_id" {
  type        = string
  description = "GitHub OAuth App client ID. Empty skips GitHub IdP (requires OIDC shim in cognito_github_oidc.tf)."
  default     = ""
  sensitive   = true
}

variable "cognito_github_client_secret" {
  type        = string
  description = "GitHub OAuth App client secret. Never commit; pass via TF_VAR_ or gitignored tfvars."
  default     = ""
  sensitive   = true
}

variable "cognito_presignup_allowlist_emails" {
  type        = list(string)
  description = "Emails allowed to federate via Hosted UI (PreSignUp). Required non-empty when enable_cognito_federation is true. Sync from invited app_user emails until the invite outbox owns this list."
  default     = []
}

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
  description = "Tailscale MagicDNS name (or 100.x IP) of the lab Envoy Gateway (tag:k8s-public-gw). Shared by all apps; Host/SNI selects piggies vs others."
  default     = "k8s-public-gw"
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

output "state_bucket_name" {
  value = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  value = aws_s3_bucket.state.arn
}

output "boundary_policy_arn" {
  value = aws_iam_policy.boundary.arn
}

output "ci_users" {
  description = "CI IAM users. Create access keys out-of-band; store only in GitHub Environments."
  value = {
    tf_state     = aws_iam_user.tf_state.arn
    tf_plan      = aws_iam_user.tf_plan.arn
    tf_apply_aws = aws_iam_user.tf_apply_aws.arn
    eso          = aws_iam_user.eso.arn
  }
}

output "ssm_sync_users" {
  description = "Path-scoped Compose ssm-sync IAM users. Create access keys out-of-band; never put keys in state outputs."
  value = {
    for key, principal in local.ssm_sync_principals : key => {
      name     = aws_iam_user.ssm_sync[key].name
      arn      = aws_iam_user.ssm_sync[key].arn
      prefixes = [for prefix in principal.prefixes : "/${prefix}"]
    }
  }
}

output "rolesanywhere_trust_anchor_arn" {
  description = "IAM Roles Anywhere Trust Anchor ARN for Compose guests (null when disabled)."
  value       = local.rolesanywhere_enabled ? aws_rolesanywhere_trust_anchor.compose_guests[0].arn : null
}

output "rolesanywhere_profiles" {
  description = "Per-app IAM Roles Anywhere profile, role ARN, and required certificate Subject CN."
  value = {
    for key, principal in local.rolesanywhere_principals : key => {
      profile_arn = aws_rolesanywhere_profile.ssm_sync_ra[key].arn
      role_arn    = aws_iam_role.ssm_sync_ra[key].arn
      cert_cn     = principal.cert_cn
      prefixes    = [for prefix in principal.prefixes : "/${prefix}"]
    }
  }
}

output "github_repo" {
  description = "GitHub repository documented for CI key scope (no OIDC on Free plan)."
  value       = var.github_repo
}

output "deferred_on_free_plan" {
  description = "Identities and features deferred until the Paid plan / advanced features."
  value = [
    "oidc_provider",
    "papita-owner",
    "papita-admin",
    "papita-viewer",
    "papita-agent-ro",
    "mfa_devices",
    "waf_cloudfront",
    "cloudfront_flat_rate_plan",
    "route53domains",
  ]
}

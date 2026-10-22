output "enabled" {
  description = "True when domain_name is set and edge resources are managed."
  value       = local.enabled
}

output "domain_name" {
  value = var.domain_name
}

output "hosted_zone_id" {
  description = "Route 53 zone ID (set NS at the external registrar to these name_servers)."
  value       = try(aws_route53_zone.public[0].zone_id, null)
}

output "name_servers" {
  description = "Delegate the domain to these nameservers at the registrar."
  value       = try(aws_route53_zone.public[0].name_servers, [])
}

output "acm_certificate_arn" {
  value = try(aws_acm_certificate.edge[0].arn, null)
}

output "cloudfront_distribution_id" {
  value = try(aws_cloudfront_distribution.edge[0].id, null)
}

output "cloudfront_domain_name" {
  value = try(aws_cloudfront_distribution.edge[0].domain_name, null)
}

output "origin_hostname" {
  value = local.origin_host
}

output "relay_instance_id" {
  value = try(aws_instance.relay[0].id, null)
}

output "relay_ipv6_address" {
  value = try(aws_instance.relay[0].ipv6_addresses[0], null)
}

output "relay_ipv4_address" {
  value = try(aws_eip.relay[0].public_ip, null)
}

output "relay_role_arn" {
  description = "Subject for Tailscale WIF (out-of-band)."
  value       = try(aws_iam_role.relay[0].arn, null)
}

output "cognito_user_pool_id" {
  value = try(aws_cognito_user_pool.edge[0].id, null)
}

output "cognito_issuer_url" {
  description = "OIDC issuer for Envoy SecurityPolicy (safe to commit)."
  value = try(
    "https://cognito-idp.${var.aws_region}.amazonaws.com/${aws_cognito_user_pool.edge[0].id}",
    null
  )
}

output "cognito_client_id" {
  value = try(aws_cognito_user_pool_client.edge[0].id, null)
}

output "cognito_client_secret" {
  description = "Copy once into the cluster Secret; never commit."
  value       = try(aws_cognito_user_pool_client.edge[0].client_secret, null)
  sensitive   = true
}

output "cognito_domain" {
  value = try(aws_cognito_user_pool_domain.edge[0].domain, null)
}

output "certmanager_user_arn" {
  description = "Create an access key out of band for the cert-manager ClusterIssuer."
  value       = try(aws_iam_user.certmanager[0].arn, null)
}

output "deferred_on_free_plan" {
  value = [
    "waf_cloudfront",
    "cloudfront_flat_rate_plan",
    "route53domains",
    "dnssec",
    "oidc_ci",
    "ssm_session_manager",
    "ssm_parameter_store",
  ]
}

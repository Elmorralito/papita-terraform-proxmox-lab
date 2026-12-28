output "enabled" {
  description = "True when domain_name is set and edge resources are managed."
  value       = local.enabled
}

output "relay_backend_hosts" {
  description = "Ordered HAProxy backends rendered into relay user_data. First healthy host is primary."
  value       = tolist(local.relay_backend_hosts)
}

output "caddy_dns01_user_arn" {
  description = "IAM user for Caddy DNS-01 on edge-gw. Create the access key out-of-band."
  value       = try(aws_iam_user.caddy_dns01[0].arn, null)
}

output "caddy_dns01_hatchet_user_arn" {
  description = "IAM user for Caddy DNS-01 on CT-HATCHET (hatchet challenge names only). Create the access key out-of-band."
  value       = try(aws_iam_user.caddy_dns01_hatchet[0].arn, null)
}

output "caddy_dns01_hatchet_names" {
  description = "TXT challenge names the CT-HATCHET DNS-01 user may change."
  value       = local.caddy_dns01_hatchet_names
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

output "cognito_federation_enabled" {
  description = "True when PreSignUp + at least one federated IdP (Google and/or GitHub) are attached."
  # local.federation_enabled touches sensitive IdP secret vars; the bool itself is not secret.
  value = nonsensitive(local.federation_enabled)
}

output "cognito_github_oidc_issuer" {
  description = "Issuer URL of the GitHub OIDC shim (null when GitHub federation is off)."
  value       = try(aws_apigatewayv2_api.cognito_github_oidc[0].api_endpoint, null)
}

output "cognito_hosted_ui_base_url" {
  description = "Hosted UI base (password + federated IdPs). Safe to commit."
  value = try(
    "https://${aws_cognito_user_pool_domain.edge[0].domain}.auth.${var.aws_region}.amazoncognito.com",
    null
  )
}

output "cognito_invite_user_arn" {
  description = "Platform invite principal. Create an access key out of band; never put on the Piggies Deployment role."
  value       = try(aws_iam_user.cognito_invite[0].arn, null)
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

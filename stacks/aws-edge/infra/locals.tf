locals {
  enabled = var.domain_name != ""

  apex        = var.domain_name
  wildcard    = local.enabled ? "*.${local.apex}" : ""
  origin_host = local.enabled ? "origin.${local.apex}" : ""
  cognito_pref = var.cognito_domain_prefix != "" ? var.cognito_domain_prefix : (
    local.enabled ? "papita-${replace(local.apex, ".", "-")}" : ""
  )

  app_fqdns = local.enabled ? [for h in var.app_hostnames : "${h}.${local.apex}"] : []

  # Managed CloudFront policy IDs (AWS global, documented in PUBLIC-EXPOSURE.md §2).
  cf_cache_disabled   = "4135ea2d-6df8-44a3-9df3-4b5a84be39ad"
  cf_origin_allviewer = "216adef6-5c7f-47e4-b989-5492eafa07d3"
  cf_security_headers = "67f7725c-6f97-4210-82d7-5512b31e9d03"

  # Static asset paths cached at CloudFront via aws_cloudfront_cache_policy.static_per_host.
  # Keyed on Host so multi-app wildcard subdomains never collide; cookies are not forwarded.
  cf_static_path_patterns = [
    "/_next/static/*",
    "/brand/*",
    "/icons/*",
    "/manual/*",
    "/swagger-ui/*",
    "/favicon.ico",
    "/apple-touch-icon.png",
    "/robots.txt",
  ]

  relay_enabled               = local.enabled && var.enable_relay
  cloudfront_enabled          = local.relay_enabled
  relay_backend_hosts_default = ["k8s-public-gw", "edge-a", "edge-b"]
  # Keep a custom relay_backend_host override when the new list is still the default.
  relay_backend_hosts = (
    length(var.relay_backend_hosts) == 0 ? [var.relay_backend_host] :
    join(",", var.relay_backend_hosts) == join(",", local.relay_backend_hosts_default) && var.relay_backend_host != "k8s-public-gw" ? [var.relay_backend_host] :
    var.relay_backend_hosts
  )

  # Federation when opted in, allowlist non-empty, and ≥1 IdP secrets present.
  # PreSignUp attaches in the same apply — see FEDERATION.md / PR #132.
  google_idp_ready = (
    var.cognito_google_client_id != "" &&
    var.cognito_google_client_secret != ""
  )
  github_idp_ready = (
    var.cognito_github_client_id != "" &&
    var.cognito_github_client_secret != ""
  )
  federation_enabled = (
    local.enabled &&
    var.enable_cognito_federation &&
    length(var.cognito_presignup_allowlist_emails) > 0 &&
    (local.google_idp_ready || local.github_idp_ready)
  )
  google_federation_enabled = local.federation_enabled && local.google_idp_ready
  github_federation_enabled = local.federation_enabled && local.github_idp_ready
  federation_idp_names = concat(
    local.google_federation_enabled ? ["Google"] : [],
    local.github_federation_enabled ? ["GitHub"] : [],
  )
}

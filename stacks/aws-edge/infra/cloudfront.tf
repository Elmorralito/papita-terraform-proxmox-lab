# Custom cache policy ($0) for static assets on the multi-app wildcard distribution.
# Unlike AWS Managed CachingOptimized, keying on Host prevents cross-app cache collisions
# (e.g. piggies.* vs nextapp.* /favicon.ico) and automatically forwards Host to Envoy
# without leaking viewer session cookies (vp_session) to origin static fetches.
resource "aws_cloudfront_cache_policy" "static_per_host" {
  count = local.cloudfront_enabled ? 1 : 0

  name        = "papita-edge-static-per-host"
  comment     = "Host-scoped static asset caching for multi-app wildcard edge (respects origin Cache-Control)"
  min_ttl     = 0
  default_ttl = 86400
  max_ttl     = 31536000

  parameters_in_cache_key_and_forwarded_to_origin {
    enable_accept_encoding_gzip   = true
    enable_accept_encoding_brotli = true

    cookies_config {
      cookie_behavior = "none"
    }

    headers_config {
      header_behavior = "whitelist"
      headers {
        items = ["Host"]
      }
    }

    query_strings_config {
      query_string_behavior = "none"
    }
  }
}

# CloudFront only when the relay origin exists (A+AAAA for origin.<domain>).
# Origin MUST have an explicit A record — otherwise the *. alias steers IPv4
# lookups back to this distribution and CF fails with a resolve/self-origin error.
resource "aws_cloudfront_distribution" "edge" {
  count = local.cloudfront_enabled ? 1 : 0

  enabled             = true
  is_ipv6_enabled     = true
  comment             = "papita edge (Free plan, no WAF)"
  price_class         = "PriceClass_100"
  aliases             = [local.apex, local.wildcard]
  http_version        = "http2and3"
  wait_for_deployment = true

  origin {
    domain_name = local.origin_host
    origin_id   = "papita-relay"

    custom_origin_config {
      http_port                = 80
      https_port               = 443
      origin_protocol_policy   = "https-only"
      origin_ssl_protocols     = ["TLSv1.2"]
      origin_read_timeout      = 60
      origin_keepalive_timeout = 5
    }

    custom_header {
      name  = "X-Origin-Verify"
      value = var.origin_verify_secret
    }
  }

  default_cache_behavior {
    target_origin_id       = "papita-relay"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["DELETE", "GET", "HEAD", "OPTIONS", "PATCH", "POST", "PUT"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id            = local.cf_cache_disabled
    origin_request_policy_id   = local.cf_origin_allviewer
    response_headers_policy_id = local.cf_security_headers
  }

  dynamic "ordered_cache_behavior" {
    for_each = local.cf_static_path_patterns
    content {
      path_pattern           = ordered_cache_behavior.value
      target_origin_id       = "papita-relay"
      viewer_protocol_policy = "redirect-to-https"
      allowed_methods        = ["GET", "HEAD"]
      cached_methods         = ["GET", "HEAD"]
      compress               = true

      cache_policy_id            = aws_cloudfront_cache_policy.static_per_host[0].id
      response_headers_policy_id = local.cf_security_headers
    }
  }

  restrictions {
    geo_restriction {
      restriction_type = length(var.geo_restriction_locations) > 0 ? "whitelist" : "none"
      locations        = var.geo_restriction_locations
    }
  }

  viewer_certificate {
    acm_certificate_arn      = aws_acm_certificate_validation.edge[0].certificate_arn
    ssl_support_method       = "sni-only"
    minimum_protocol_version = "TLSv1.2_2021"
  }

  lifecycle {
    prevent_destroy = true
  }
}

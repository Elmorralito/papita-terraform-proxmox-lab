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

  ordered_cache_behavior {
    path_pattern           = "/_next/static/*"
    target_origin_id       = "papita-relay"
    viewer_protocol_policy = "redirect-to-https"
    allowed_methods        = ["GET", "HEAD"]
    cached_methods         = ["GET", "HEAD"]
    compress               = true

    cache_policy_id            = local.cf_cache_optimized
    origin_request_policy_id   = local.cf_origin_allviewer
    response_headers_policy_id = local.cf_security_headers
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

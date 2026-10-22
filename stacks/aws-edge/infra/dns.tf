resource "aws_route53_zone" "public" {
  count = local.enabled ? 1 : 0

  name = local.apex

  lifecycle {
    prevent_destroy = true
  }
}

resource "aws_route53_record" "caa" {
  count = local.enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.apex
  type    = "CAA"
  ttl     = 300
  # Amazon = CloudFront/ACM. Let's Encrypt = Envoy Gateway wildcard (DNS-01).
  # Omitting LE would block lab cert issuance (R15 / Phase 2).
  records = [
    "0 issue \"amazon.com\"",
    "0 issue \"letsencrypt.org\"",
    "0 issuewild \"amazon.com\"",
    "0 issuewild \"letsencrypt.org\"",
  ]
}

resource "aws_route53_record" "origin_a" {
  count = local.relay_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.origin_host
  type    = "A"
  ttl     = 60
  records = [aws_eip.relay[0].public_ip]
}

resource "aws_route53_record" "origin_aaaa" {
  count = local.relay_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.origin_host
  type    = "AAAA"
  ttl     = 60
  records = [aws_instance.relay[0].ipv6_addresses[0]]
}

resource "aws_route53_record" "apex_alias" {
  count = local.cloudfront_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.apex
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.edge[0].domain_name
    zone_id                = aws_cloudfront_distribution.edge[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "apex_alias_aaaa" {
  count = local.cloudfront_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.apex
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.edge[0].domain_name
    zone_id                = aws_cloudfront_distribution.edge[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "wildcard_alias" {
  count = local.cloudfront_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.wildcard
  type    = "A"

  alias {
    name                   = aws_cloudfront_distribution.edge[0].domain_name
    zone_id                = aws_cloudfront_distribution.edge[0].hosted_zone_id
    evaluate_target_health = false
  }
}

resource "aws_route53_record" "wildcard_alias_aaaa" {
  count = local.cloudfront_enabled ? 1 : 0

  zone_id = aws_route53_zone.public[0].zone_id
  name    = local.wildcard
  type    = "AAAA"

  alias {
    name                   = aws_cloudfront_distribution.edge[0].domain_name
    zone_id                = aws_cloudfront_distribution.edge[0].hosted_zone_id
    evaluate_target_health = false
  }
}

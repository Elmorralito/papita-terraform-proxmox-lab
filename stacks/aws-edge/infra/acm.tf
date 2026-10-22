resource "aws_acm_certificate" "edge" {
  count    = local.enabled ? 1 : 0
  provider = aws.us_east_1

  domain_name               = local.apex
  subject_alternative_names = [local.wildcard]
  validation_method         = "DNS"

  lifecycle {
    create_before_destroy = true
    prevent_destroy       = true
  }
}

resource "aws_route53_record" "acm_validation" {
  for_each = local.enabled ? {
    for dvo in aws_acm_certificate.edge[0].domain_validation_options :
    dvo.domain_name => {
      name  = dvo.resource_record_name
      type  = dvo.resource_record_type
      value = dvo.resource_record_value
    }
  } : {}

  allow_overwrite = true
  zone_id         = aws_route53_zone.public[0].zone_id
  name            = each.value.name
  type            = each.value.type
  ttl             = 60
  records         = [each.value.value]
}

resource "aws_acm_certificate_validation" "edge" {
  count    = local.enabled ? 1 : 0
  provider = aws.us_east_1

  certificate_arn         = aws_acm_certificate.edge[0].arn
  validation_record_fqdns = [for r in aws_route53_record.acm_validation : r.fqdn]
}

# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_archive"></a> [archive](#requirement\_archive) | ~> 2.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.70 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_archive"></a> [archive](#provider\_archive) | 2.8.1 |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |
| <a name="provider_aws.us_east_1"></a> [aws.us\_east\_1](#provider\_aws.us\_east\_1) | 6.75.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_acm_certificate.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate) | resource |
| [aws_acm_certificate_validation.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/acm_certificate_validation) | resource |
| [aws_apigatewayv2_api.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_api) | resource |
| [aws_apigatewayv2_integration.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_integration) | resource |
| [aws_apigatewayv2_route.cognito_github_oidc_default](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_route) | resource |
| [aws_apigatewayv2_stage.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/apigatewayv2_stage) | resource |
| [aws_cloudfront_cache_policy.static_per_host](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_cache_policy) | resource |
| [aws_cloudfront_distribution.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cloudfront_distribution) | resource |
| [aws_cognito_identity_provider.github](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_identity_provider) | resource |
| [aws_cognito_identity_provider.google](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_identity_provider) | resource |
| [aws_cognito_managed_login_branding.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_managed_login_branding) | resource |
| [aws_cognito_user_pool.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_user_pool) | resource |
| [aws_cognito_user_pool_client.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_user_pool_client) | resource |
| [aws_cognito_user_pool_domain.edge](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/cognito_user_pool_domain) | resource |
| [aws_eip.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip) | resource |
| [aws_eip_association.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/eip_association) | resource |
| [aws_iam_instance_profile.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_instance_profile) | resource |
| [aws_iam_role.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.cognito_presignup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role) | resource |
| [aws_iam_role_policy.cognito_github_oidc_kms](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy.relay_ssm](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy) | resource |
| [aws_iam_role_policy_attachment.cognito_github_oidc_basic](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_role_policy_attachment.cognito_presignup_basic](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_role_policy_attachment) | resource |
| [aws_iam_user.caddy_dns01](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user.caddy_dns01_hatchet](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user.certmanager](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user.cognito_invite](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user_policy.caddy_dns01](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_iam_user_policy.caddy_dns01_hatchet](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_iam_user_policy.certmanager](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_iam_user_policy.cognito_invite](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_instance.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/instance) | resource |
| [aws_internet_gateway.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/internet_gateway) | resource |
| [aws_kms_alias.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_alias) | resource |
| [aws_kms_key.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/kms_key) | resource |
| [aws_lambda_function.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_function) | resource |
| [aws_lambda_function.cognito_presignup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_function) | resource |
| [aws_lambda_permission.cognito_github_oidc_apigw](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_permission) | resource |
| [aws_lambda_permission.cognito_presignup](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/lambda_permission) | resource |
| [aws_route53_record.acm_validation](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.apex_alias](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.apex_alias_aaaa](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.caa](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.origin_a](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.origin_aaaa](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.wildcard_alias](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_record.wildcard_alias_aaaa](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_record) | resource |
| [aws_route53_zone.public](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route53_zone) | resource |
| [aws_route_table.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table) | resource |
| [aws_route_table_association.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/route_table_association) | resource |
| [aws_security_group.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_security_group.relay_cf_v4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/security_group) | resource |
| [aws_subnet.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/subnet) | resource |
| [aws_vpc.relay](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/vpc) | resource |
| [archive_file.cognito_github_oidc](https://registry.terraform.io/providers/hashicorp/archive/latest/docs/data-sources/file) | data source |
| [archive_file.cognito_presignup](https://registry.terraform.io/providers/hashicorp/archive/latest/docs/data-sources/file) | data source |
| [aws_ec2_managed_prefix_list.cloudfront_origin_v4](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ec2_managed_prefix_list) | data source |
| [aws_ec2_managed_prefix_list.cloudfront_origin_v6](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ec2_managed_prefix_list) | data source |
| [aws_iam_policy.boundary](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy_document.cognito_github_oidc_assume](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.cognito_presignup_assume](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_ssm_parameter.al2023_minimal](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/ssm_parameter) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_allowed_ssh_ipv6_cidrs"></a> [allowed\_ssh\_ipv6\_cidrs](#input\_allowed\_ssh\_ipv6\_cidrs) | Optional IPv6 CIDRs for SSH to the relay (default: none; use SSM). | `list(string)` | `[]` | no |
| <a name="input_app_hostnames"></a> [app\_hostnames](#input\_app\_hostnames) | App host labels under the apex (e.g. piggies → piggies.example.com). Used for Cognito callbacks and future aliases. | `list(string)` | <pre>[<br/>  "piggies"<br/>]</pre> | no |
| <a name="input_aws_region"></a> [aws\_region](#input\_aws\_region) | Project selected Region. Must stay us-east-2 on the Free plan. | `string` | `"us-east-2"` | no |
| <a name="input_cognito_domain_prefix"></a> [cognito\_domain\_prefix](#input\_cognito\_domain\_prefix) | Cognito hosted UI prefix (must be globally unique). Empty derives from domain\_name. | `string` | `""` | no |
| <a name="input_cognito_github_client_id"></a> [cognito\_github\_client\_id](#input\_cognito\_github\_client\_id) | GitHub OAuth App client ID. Empty skips GitHub IdP (requires OIDC shim in cognito\_github\_oidc.tf). | `string` | `""` | no |
| <a name="input_cognito_github_client_secret"></a> [cognito\_github\_client\_secret](#input\_cognito\_github\_client\_secret) | GitHub OAuth App client secret. Never commit; pass via TF\_VAR\_ or gitignored tfvars. | `string` | `""` | no |
| <a name="input_cognito_google_client_id"></a> [cognito\_google\_client\_id](#input\_cognito\_google\_client\_id) | Google OAuth client ID for Cognito identity provider. Empty skips Google IdP. | `string` | `""` | no |
| <a name="input_cognito_google_client_secret"></a> [cognito\_google\_client\_secret](#input\_cognito\_google\_client\_secret) | Google OAuth client secret for Cognito identity provider. Never commit; pass via TF\_VAR\_ or gitignored tfvars. | `string` | `""` | no |
| <a name="input_cognito_presignup_allowlist_emails"></a> [cognito\_presignup\_allowlist\_emails](#input\_cognito\_presignup\_allowlist\_emails) | Emails allowed to federate via Hosted UI (PreSignUp). Required non-empty when enable\_cognito\_federation is true. Sync from invited app\_user emails until the invite outbox owns this list. | `list(string)` | `[]` | no |
| <a name="input_domain_name"></a> [domain\_name](#input\_domain\_name) | Public apex domain (bought at an external registrar). Empty = scaffold only (no edge resources). | `string` | `""` | no |
| <a name="input_enable_cognito_federation"></a> [enable\_cognito\_federation](#input\_enable\_cognito\_federation) | When true (and PreSignUp allowlist + at least one of Google/GitHub secrets are set), attach PreSignUp and enable those IdPs on the Envoy app client in the same apply. Default false — keep COGNITO-only until Lambda is confirmed on the Free plan. | `bool` | `false` | no |
| <a name="input_enable_relay"></a> [enable\_relay](#input\_enable\_relay) | Create the IPv6-only relay VPC and instance. Set false to bring up DNS/ACM/Cognito/CloudFront first. | `bool` | `true` | no |
| <a name="input_geo_restriction_locations"></a> [geo\_restriction\_locations](#input\_geo\_restriction\_locations) | ISO country codes allowed to reach CloudFront (whitelist). Empty disables geo restriction. | `list(string)` | <pre>[<br/>  "CO",<br/>  "US"<br/>]</pre> | no |
| <a name="input_origin_verify_secret"></a> [origin\_verify\_secret](#input\_origin\_verify\_secret) | Shared secret for CloudFront custom origin header X-Origin-Verify. Same value goes into the cluster origin-verify Secret. | `string` | `""` | no |
| <a name="input_relay_backend_host"></a> [relay\_backend\_host](#input\_relay\_backend\_host) | Compatibility primary MagicDNS name (or 100.x IP). Used when relay\_backend\_hosts is empty, or when the list is still the default and this value is not k8s-public-gw. | `string` | `"k8s-public-gw"` | no |
| <a name="input_relay_backend_hosts"></a> [relay\_backend\_hosts](#input\_relay\_backend\_hosts) | Ordered HAProxy backends. The first healthy host is primary; later hosts are backups. Default keeps K8s first and adds Compose edge-a/edge-b without flipping. | `list(string)` | <pre>[<br/>  "k8s-public-gw",<br/>  "edge-a",<br/>  "edge-b"<br/>]</pre> | no |
| <a name="input_relay_instance_type"></a> [relay\_instance\_type](#input\_relay\_instance\_type) | Relay instance type. On the Free account plan must be Free Tier–eligible (t4g.nano is denied). Default t3.micro (x86). | `string` | `"t3.micro"` | no |
| <a name="input_ts_advertise_tags"></a> [ts\_advertise\_tags](#input\_ts\_advertise\_tags) | Comma-separated Tailscale tags for the relay (must exist in ACL tagOwners). Empty skips --advertise-tags. | `string` | `"tag:aws-edge"` | no |
| <a name="input_ts_auth_key"></a> [ts\_auth\_key](#input\_ts\_auth\_key) | One-off Tailscale auth key. Free-plan SCP blocks SSM; pass via gitignored tfvars or TF\_VAR\_ts\_auth\_key. Clear after join; lifecycle ignores user\_data drift. | `string` | `""` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_acm_certificate_arn"></a> [acm\_certificate\_arn](#output\_acm\_certificate\_arn) | n/a |
| <a name="output_caddy_dns01_hatchet_names"></a> [caddy\_dns01\_hatchet\_names](#output\_caddy\_dns01\_hatchet\_names) | TXT challenge names the CT-HATCHET DNS-01 user may change. |
| <a name="output_caddy_dns01_hatchet_user_arn"></a> [caddy\_dns01\_hatchet\_user\_arn](#output\_caddy\_dns01\_hatchet\_user\_arn) | IAM user for Caddy DNS-01 on CT-HATCHET (hatchet challenge names only). Create the access key out-of-band. |
| <a name="output_caddy_dns01_user_arn"></a> [caddy\_dns01\_user\_arn](#output\_caddy\_dns01\_user\_arn) | IAM user for Caddy DNS-01 on edge-gw. Create the access key out-of-band. |
| <a name="output_certmanager_user_arn"></a> [certmanager\_user\_arn](#output\_certmanager\_user\_arn) | Create an access key out of band for the cert-manager ClusterIssuer. |
| <a name="output_cloudfront_distribution_id"></a> [cloudfront\_distribution\_id](#output\_cloudfront\_distribution\_id) | n/a |
| <a name="output_cloudfront_domain_name"></a> [cloudfront\_domain\_name](#output\_cloudfront\_domain\_name) | n/a |
| <a name="output_cognito_client_id"></a> [cognito\_client\_id](#output\_cognito\_client\_id) | n/a |
| <a name="output_cognito_client_secret"></a> [cognito\_client\_secret](#output\_cognito\_client\_secret) | Copy once into the cluster Secret; never commit. |
| <a name="output_cognito_domain"></a> [cognito\_domain](#output\_cognito\_domain) | n/a |
| <a name="output_cognito_federation_enabled"></a> [cognito\_federation\_enabled](#output\_cognito\_federation\_enabled) | True when PreSignUp + at least one federated IdP (Google and/or GitHub) are attached. |
| <a name="output_cognito_github_oidc_issuer"></a> [cognito\_github\_oidc\_issuer](#output\_cognito\_github\_oidc\_issuer) | Issuer URL of the GitHub OIDC shim (null when GitHub federation is off). |
| <a name="output_cognito_hosted_ui_base_url"></a> [cognito\_hosted\_ui\_base\_url](#output\_cognito\_hosted\_ui\_base\_url) | Hosted UI base (password + federated IdPs). Safe to commit. |
| <a name="output_cognito_invite_user_arn"></a> [cognito\_invite\_user\_arn](#output\_cognito\_invite\_user\_arn) | Platform invite principal. Create an access key out of band; never put on the Piggies Deployment role. |
| <a name="output_cognito_issuer_url"></a> [cognito\_issuer\_url](#output\_cognito\_issuer\_url) | OIDC issuer for Envoy SecurityPolicy (safe to commit). |
| <a name="output_cognito_user_pool_id"></a> [cognito\_user\_pool\_id](#output\_cognito\_user\_pool\_id) | n/a |
| <a name="output_deferred_on_free_plan"></a> [deferred\_on\_free\_plan](#output\_deferred\_on\_free\_plan) | n/a |
| <a name="output_domain_name"></a> [domain\_name](#output\_domain\_name) | n/a |
| <a name="output_enabled"></a> [enabled](#output\_enabled) | True when domain\_name is set and edge resources are managed. |
| <a name="output_hosted_zone_id"></a> [hosted\_zone\_id](#output\_hosted\_zone\_id) | Route 53 zone ID (set NS at the external registrar to these name\_servers). |
| <a name="output_name_servers"></a> [name\_servers](#output\_name\_servers) | Delegate the domain to these nameservers at the registrar. |
| <a name="output_origin_hostname"></a> [origin\_hostname](#output\_origin\_hostname) | n/a |
| <a name="output_relay_backend_hosts"></a> [relay\_backend\_hosts](#output\_relay\_backend\_hosts) | Ordered HAProxy backends rendered into relay user\_data. First healthy host is primary. |
| <a name="output_relay_instance_id"></a> [relay\_instance\_id](#output\_relay\_instance\_id) | n/a |
| <a name="output_relay_ipv4_address"></a> [relay\_ipv4\_address](#output\_relay\_ipv4\_address) | n/a |
| <a name="output_relay_ipv6_address"></a> [relay\_ipv6\_address](#output\_relay\_ipv6\_address) | n/a |
| <a name="output_relay_role_arn"></a> [relay\_role\_arn](#output\_relay\_role\_arn) | Subject for Tailscale WIF (out-of-band). |
<!-- END_TF_DOCS -->

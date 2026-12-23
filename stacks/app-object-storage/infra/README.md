# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_aws"></a> [aws](#requirement\_aws) | ~> 6.70 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_aws"></a> [aws](#provider\_aws) | 6.75.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [aws_iam_user.app_docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user.backup_writer](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user) | resource |
| [aws_iam_user_policy.app_docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_iam_user_policy.backup_writer](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/iam_user_policy) | resource |
| [aws_s3_bucket.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket) | resource |
| [aws_s3_bucket_lifecycle_configuration.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_lifecycle_configuration.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_lifecycle_configuration) | resource |
| [aws_s3_bucket_logging.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_logging) | resource |
| [aws_s3_bucket_ownership_controls.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_ownership_controls.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_ownership_controls.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_ownership_controls) | resource |
| [aws_s3_bucket_policy.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_policy.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_policy) | resource |
| [aws_s3_bucket_public_access_block.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_public_access_block.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_public_access_block) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_server_side_encryption_configuration.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_server_side_encryption_configuration) | resource |
| [aws_s3_bucket_versioning.backups](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_s3_bucket_versioning.documents](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/resources/s3_bucket_versioning) | resource |
| [aws_caller_identity.current](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/caller_identity) | data source |
| [aws_iam_policy.boundary](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy) | data source |
| [aws_iam_policy_document.app_docs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.backup_writer](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.backups_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.documents_bucket](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |
| [aws_iam_policy_document.documents_logs](https://registry.terraform.io/providers/hashicorp/aws/latest/docs/data-sources/iam_policy_document) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_app_iam_user_name"></a> [app\_iam\_user\_name](#input\_app\_iam\_user\_name) | Least-privilege IAM user for the Piggies DocumentStore adapter. Keys created out-of-band. | `string` | `"papita-piggies-docs"` | no |
| <a name="input_aws_region"></a> [aws\_region](#input\_aws\_region) | Project Region (selected Region). Must be us-east-2 on the Free plan. | `string` | `"us-east-2"` | no |
| <a name="input_boundary_policy_name"></a> [boundary\_policy\_name](#input\_boundary\_policy\_name) | Existing permissions boundary from stacks/aws-bootstrap (papita-boundary). | `string` | `"papita-boundary"` | no |
| <a name="input_document_bucket_name"></a> [document\_bucket\_name](#input\_document\_bucket\_name) | Private S3 bucket for Piggies document payloads. Empty derives papita-piggies-docs-<account>-<region>. Must not be the Terraform state bucket. | `string` | `""` | no |
| <a name="input_enable_access_logging"></a> [enable\_access\_logging](#input\_enable\_access\_logging) | Create a sibling access-logs bucket and enable S3 server access logging on the document bucket. | `bool` | `true` | no |
| <a name="input_noncurrent_version_expiration_days"></a> [noncurrent\_version\_expiration\_days](#input\_noncurrent\_version\_expiration\_days) | Expire noncurrent object versions after this many days (migration rollback window). | `number` | `90` | no |
| <a name="input_object_key_prefixes"></a> [object\_key\_prefixes](#input\_object\_key\_prefixes) | Allowed app object key prefixes (receipt ri/{tenant\_id}/{bundle\_id}, PO attachment po/{tenant\_id}/{attachment\_id}). | `list(string)` | <pre>[<br/>  "ri/",<br/>  "po/"<br/>]</pre> | no |
| <a name="input_state_bucket_name"></a> [state\_bucket\_name](#input\_state\_bucket\_name) | Terraform state bucket name — used only to refuse accidental reuse as the document bucket. | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_app_iam_user_arn"></a> [app\_iam\_user\_arn](#output\_app\_iam\_user\_arn) | Least-privilege IAM user for the app. Create access keys out-of-band. |
| <a name="output_app_iam_user_name"></a> [app\_iam\_user\_name](#output\_app\_iam\_user\_name) | IAM user name for create-access-key / rotation. |
| <a name="output_backup_bucket_name"></a> [backup\_bucket\_name](#output\_backup\_bucket\_name) | Private S3 bucket for TrueNAS config export and critical snapshot copies. |
| <a name="output_backup_writer_arn"></a> [backup\_writer\_arn](#output\_backup\_writer\_arn) | IAM user for TrueNAS Cloud Backup of config export and critical snapshots. Keys are created out of band. |
| <a name="output_document_access_logs_bucket_name"></a> [document\_access\_logs\_bucket\_name](#output\_document\_access\_logs\_bucket\_name) | Sibling access-logs bucket when enable\_access\_logging is true; empty otherwise. |
| <a name="output_document_bucket_arn"></a> [document\_bucket\_arn](#output\_document\_bucket\_arn) | ARN of the Piggies document bucket. |
| <a name="output_document_bucket_name"></a> [document\_bucket\_name](#output\_document\_bucket\_name) | Private S3 bucket for Piggies DocumentStore payloads. |
| <a name="output_document_bucket_region"></a> [document\_bucket\_region](#output\_document\_bucket\_region) | Region of the document bucket (selected Region). |
| <a name="output_document_s3_endpoint"></a> [document\_s3\_endpoint](#output\_document\_s3\_endpoint) | Regional HTTPS endpoint for the DocumentStore adapter (no trailing slash). |
| <a name="output_helm_secret_hints"></a> [helm\_secret\_hints](#output\_helm\_secret\_hints) | Env keys to inject into piggies-vetpharma-app (never commit values). |
| <a name="output_object_key_prefixes"></a> [object\_key\_prefixes](#output\_object\_key\_prefixes) | Allowed object key prefixes (ri/, po/). |
<!-- END_TF_DOCS -->

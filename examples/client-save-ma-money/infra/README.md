# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.73.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_smm_api"></a> [smm\_api](#module\_smm\_api) | ../../../modules/qemu-guest | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_clone_vmid"></a> [clone\_vmid](#input\_clone\_vmid) | n/a | `number` | `null` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | n/a | `bool` | `false` | no |
| <a name="input_minio_endpoint"></a> [minio\_endpoint](#input\_minio\_endpoint) | n/a | `string` | `"http://100.81.26.61:9000"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | n/a | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | n/a | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
<!-- END_TF_DOCS -->

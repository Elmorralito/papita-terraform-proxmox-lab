# infra

Thin Terraform root for the misc-core spoke → `modules/misc-core` (PostgreSQL OCI CT).

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |
| <a name="requirement_random"></a> [random](#requirement\_random) | ~> 3.6 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_postgres"></a> [postgres](#module\_postgres) | ../../../modules/misc-core | n/a |
| <a name="module_stateful_firewall"></a> [stateful\_firewall](#module\_stateful\_firewall) | ../../../modules/pve-guest-firewall | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_credential_rotation_epoch"></a> [credential\_rotation\_epoch](#input\_credential\_rotation\_epoch) | Bump to regenerate POSTGRES\_PASSWORD (see module credentials\_rotation). 3 = 2026-12-23 rotation after the superuser password was exposed in CT config output. | `number` | `3` | no |
| <a name="input_hub_state_bucket"></a> [hub\_state\_bucket](#input\_hub\_state\_bucket) | n/a | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |
| <a name="input_hub_state_key"></a> [hub\_state\_key](#input\_hub\_state\_key) | n/a | `string` | `"proxmox-lab/lab/terraform.tfstate"` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN CIDR for the Postgres CT. | `string` | `"172.16.20.10/16"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, pull OCI image and create the Postgres CT on Proxmox. | `bool` | `false` | no |
| <a name="input_postgres_oci_reference"></a> [postgres\_oci\_reference](#input\_postgres\_oci\_reference) | Pinned official postgres OCI reference. | `string` | `"docker.io/library/postgres:18"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_sandbox_pr"></a> [sandbox\_pr](#input\_sandbox\_pr) | When set (CI PR sandbox), isolate guests from production: unique name/VMID/IP<br/>and small disks (8G/8G). Null means production defaults (VMID 230, 16G/128G).<br/>Sandbox VMIDs use band 850–899; never overlap production 230. | `number` | `null` | no |
| <a name="input_sandbox_vmid"></a> [sandbox\_vmid](#input\_sandbox\_vmid) | Optional explicit sandbox VMID (850–899). CI preflight sets this after a free-slot check. | `number` | `null` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Use spoke\_contract.fixture.json instead of AWS S3 remote state. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Read hub spoke\_contract from AWS S3. Mutually exclusive with use\_fixture in practice. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_contract_version"></a> [contract\_version](#output\_contract\_version) | n/a |
| <a name="output_credentials_rotation"></a> [credentials\_rotation](#output\_credentials\_rotation) | n/a |
| <a name="output_ha_disk_storage"></a> [ha\_disk\_storage](#output\_ha\_disk\_storage) | n/a |
| <a name="output_ha_group"></a> [ha\_group](#output\_ha\_group) | n/a |
| <a name="output_ha_nodes"></a> [ha\_nodes](#output\_ha\_nodes) | n/a |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | n/a |
| <a name="output_live_reconciled"></a> [live\_reconciled](#output\_live\_reconciled) | n/a |
| <a name="output_media_storage"></a> [media\_storage](#output\_media\_storage) | n/a |
| <a name="output_oci_image_id"></a> [oci\_image\_id](#output\_oci\_image\_id) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
| <a name="output_postgres"></a> [postgres](#output\_postgres) | n/a |
| <a name="output_postgres_credentials"></a> [postgres\_credentials](#output\_postgres\_credentials) | n/a |
<!-- END_TF_DOCS -->

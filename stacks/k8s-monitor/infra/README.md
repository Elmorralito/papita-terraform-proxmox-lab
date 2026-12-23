# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_monitor"></a> [monitor](#module\_monitor) | ../../../modules/k8s-monitor | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `64` | no |
| <a name="input_hub_state_bucket"></a> [hub\_state\_bucket](#input\_hub\_state\_bucket) | n/a | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |
| <a name="input_hub_state_key"></a> [hub\_state\_key](#input\_hub\_state\_key) | n/a | `string` | `"proxmox-lab/lab/terraform.tfstate"` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN CIDR for the monitoring CT. | `string` | `"172.16.20.11/16"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the Debian LXC on Proxmox (requires ostemplate). | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `8192` | no |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | LXC template volume id when manage=true. Default matches connectors/clients.registry.yaml so terraformer apply can manage the CT without a separate TF\_VAR. | `string` | `"truenas-nfs-media:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_sandbox_pr"></a> [sandbox\_pr](#input\_sandbox\_pr) | When set (CI PR sandbox), isolate guests from production: unique name/VMID/IP<br/>and smaller disk. Null means production defaults (VMID 231, 64G).<br/>Sandbox VMIDs use band 850–899; never overlap production 231. | `number` | `null` | no |
| <a name="input_sandbox_vmid"></a> [sandbox\_vmid](#input\_sandbox\_vmid) | Optional explicit sandbox VMID (850–899). CI preflight sets this after a free-slot check. | `number` | `null` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Use spoke\_contract.fixture.json instead of AWS S3 remote state. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Read hub spoke\_contract from AWS S3. Mutually exclusive with use\_fixture in practice. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_contract_version"></a> [contract\_version](#output\_contract\_version) | n/a |
| <a name="output_ha_disk_storage"></a> [ha\_disk\_storage](#output\_ha\_disk\_storage) | n/a |
| <a name="output_ha_group"></a> [ha\_group](#output\_ha\_group) | n/a |
| <a name="output_ha_nodes"></a> [ha\_nodes](#output\_ha\_nodes) | n/a |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | n/a |
| <a name="output_live_reconciled"></a> [live\_reconciled](#output\_live\_reconciled) | n/a |
| <a name="output_monitor"></a> [monitor](#output\_monitor) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
<!-- END_TF_DOCS -->

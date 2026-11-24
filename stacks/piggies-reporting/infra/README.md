# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.123.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_reporting"></a> [reporting](#module\_reporting) | ../../../modules/piggies-reporting | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `40` | no |
| <a name="input_hub_state_bucket"></a> [hub\_state\_bucket](#input\_hub\_state\_bucket) | n/a | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |
| <a name="input_hub_state_key"></a> [hub\_state\_key](#input\_hub\_state\_key) | n/a | `string` | `"proxmox-lab/lab/terraform.tfstate"` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN CIDR for the piggies-reporting VM. | `string` | `"172.16.20.12/16"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, clone template 9000 and create the Debian QEMU VM on Proxmox. | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | Dedicated ceiling RAM in MiB (12 GiB default). | `number` | `12288` | no |
| <a name="input_memory_min_mb"></a> [memory\_min\_mb](#input\_memory\_min\_mb) | Virtio-balloon minimum guaranteed RAM in MiB (6 GiB default). | `number` | `6144` | no |
| <a name="input_preferred_node"></a> [preferred\_node](#input\_preferred\_node) | Preferred PVE node for piggies-reporting VM (pve-003 has 16 cores and 18.5 GiB free RAM). | `string` | `"pve-003"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_ssh_private_key_file"></a> [proxmox\_ssh\_private\_key\_file](#input\_proxmox\_ssh\_private\_key\_file) | n/a | `string` | `null` | no |
| <a name="input_proxmox_ssh_username"></a> [proxmox\_ssh\_username](#input\_proxmox\_ssh\_username) | n/a | `string` | `"root"` | no |
| <a name="input_sandbox_pr"></a> [sandbox\_pr](#input\_sandbox\_pr) | Optional CI PR sandbox number (VMID 850–899). | `number` | `null` | no |
| <a name="input_sandbox_vmid"></a> [sandbox\_vmid](#input\_sandbox\_vmid) | Optional explicit sandbox VMID (850–899). | `number` | `null` | no |
| <a name="input_ssh_public_key"></a> [ssh\_public\_key](#input\_ssh\_public\_key) | Operator SSH public key for cloud-init (debian). Empty → load from ssh\_public\_key\_file when manage=true. | `string` | `""` | no |
| <a name="input_ssh_public_key_file"></a> [ssh\_public\_key\_file](#input\_ssh\_public\_key\_file) | Path to an SSH public key file used when ssh\_public\_key is empty (Atlantis sets TF\_VAR\_ssh\_public\_key\_file). | `string` | `"/home/nkwn/.ssh/id_ed25519.pub"` | no |
| <a name="input_template_vm_id"></a> [template\_vm\_id](#input\_template\_vm\_id) | n/a | `number` | `9000` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Use spoke\_contract.fixture.json instead of AWS S3 remote state. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Read hub spoke\_contract from AWS S3. | `bool` | `false` | no |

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
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
| <a name="output_reporting"></a> [reporting](#output\_reporting) | n/a |
<!-- END_TF_DOCS -->

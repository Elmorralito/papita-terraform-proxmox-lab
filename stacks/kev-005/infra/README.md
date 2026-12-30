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
| <a name="module_kev_ct"></a> [kev\_ct](#module\_kev\_ct) | ../../../modules/lxc-guest | n/a |
| <a name="module_kev_firewall"></a> [kev\_firewall](#module\_kev\_firewall) | ../../../modules/pve-guest-firewall | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `32` | no |
| <a name="input_hub_state_bucket"></a> [hub\_state\_bucket](#input\_hub\_state\_bucket) | n/a | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |
| <a name="input_hub_state_key"></a> [hub\_state\_key](#input\_hub\_state\_key) | n/a | `string` | `"proxmox-lab/lab/terraform.tfstate"` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static IPv4 CIDR for the kev-005 LXC container on EVPN vnlab. | `string` | `"10.20.40.14/24"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, manage CT 234 (kev-005) on Proxmox. Import live CT 234 before setting true. | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `8192` | no |
| <a name="input_node"></a> [node](#input\_node) | Target Proxmox node hosting the GTX 1050 Mobile GPU. | `string` | `"pve-005"` | no |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | LXC template volume id when manage=true. | `string` | `"local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | Local storage pool on pve-005 (non-HA, pinned to GPU host). | `string` | `"local-lvm"` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Use spoke\_contract.fixture.json instead of AWS S3 remote state. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Read hub spoke\_contract from AWS S3. Mutually exclusive with use\_fixture in practice. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
<!-- END_TF_DOCS -->

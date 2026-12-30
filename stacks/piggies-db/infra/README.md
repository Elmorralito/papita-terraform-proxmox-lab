# infra

<!-- BEGIN_TF_DOCS -->
VM-265 (piggies-db): dedicated isolated QEMU VM for Piggies-VetPharma-Track
production PostgreSQL.

Isolates regulated VetPharma VFD/ledger data from shared CT-230 (misc-core-postgres):
- Dedicated QEMU kernel boundary (cloned from template 9000 on pve-001)
- 4 vCPU / 8 GiB RAM / 64 GiB HA disk on truenas-nfs-pve
- Proxmox delete protection enabled (protection = true)
- Strict PVE firewall: TCP 5432 allowed ONLY from CT-264 (172.16.20.64)

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.125.2 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_piggies_db"></a> [piggies\_db](#module\_piggies\_db) | ../../../modules/qemu-guest | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_virtual_environment_firewall_options.piggies_db](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_firewall_options) | resource |
| [proxmox_virtual_environment_firewall_rules.piggies_db](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_firewall_rules) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attach_piggies_db_group"></a> [attach\_piggies\_db\_group](#input\_attach\_piggies\_db\_group) | When true with manage, attach the piggies-db PVE firewall security group to VM 265. | `bool` | `true` | no |
| <a name="input_clone_vmid"></a> [clone\_vmid](#input\_clone\_vmid) | Proxmox QEMU cloud-init template VMID (default 9000 debian-13-genericcloud on pve-001). | `number` | `9000` | no |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `64` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN CIDR for VM 265 (piggies-db). | `string` | `"172.16.20.65/16"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create VM 265 (piggies-db) on Proxmox. Fixture plans stay false. | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `8192` | no |
| <a name="input_node"></a> [node](#input\_node) | Primary Proxmox node for VM 265 (co-located with CT 264 piggies-prod on pve-002). | `string` | `"pve-002"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Offline fixture plan toggle (required by reusable-iac). | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Remote state toggle (required by reusable-iac). | `bool` | `false` | no |
| <a name="input_user_data_file_id"></a> [user\_data\_file\_id](#input\_user\_data\_file\_id) | Optional cloud-init snippet volume id on truenas-nfs-media. | `string` | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | n/a |
| <a name="output_firewall_attached"></a> [firewall\_attached](#output\_firewall\_attached) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
<!-- END_TF_DOCS -->

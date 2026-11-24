# modules/piggies-reporting

Standalone Debian 13 QEMU VM (`VMID 235`, `172.16.20.12/16`) hosting **Apache Superset** for `Piggies-VetPharma-Track`.

- Clones template VMID `9000` (`debian-13-genericcloud`) onto `truenas-nfs-main`.
- Preferred node: `pve-003` (HA failover to `pve-001`, `pve-004`).
- Dynamic memory ballooning (`virtio_balloon`): `floating = 6144` MiB (6 GiB floor) up to `dedicated = 12288` MiB (12 GiB ceiling).
- Queries `misc-core-postgres` (`172.16.20.10:5432`) via read-only `v_bi_*` views (`piggies_bi_ro`) and stores Superset metadata in `superset_meta`.

<!-- BEGIN_TF_DOCS -->
piggies-reporting — Standalone Debian 13 QEMU VM for Apache Superset BI
(Docker Compose under stacks/piggies-reporting/addons/; dynamic 6 GiB - 12 GiB virtio-balloon RAM).

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.123.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.123.1 |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_guest"></a> [guest](#module\_guest) | ../qemu-guest | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_virtual_environment_file.cloud_init](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `40` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | PVE nodes for HA node-affinity (PVE 9+; prefers var.node first). | `list(string)` | n/a | yes |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN address as CIDR (host bits + mask matching lan). | `string` | `"172.16.20.12/16"` | no |
| <a name="input_lan_cidr"></a> [lan\_cidr](#input\_lan\_cidr) | Used to validate ipv4\_address is inside the lab LAN. | `string` | n/a | yes |
| <a name="input_lan_gateway"></a> [lan\_gateway](#input\_lan\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, clone VMID 9000 and create the Proxmox QEMU VM. | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | Dedicated (scale-out ceiling) RAM in MiB (12 GiB default). | `number` | `12288` | no |
| <a name="input_memory_min_mb"></a> [memory\_min\_mb](#input\_memory\_min\_mb) | Guaranteed baseline floor (virtio-balloon floating) RAM in MiB (6 GiB default). | `number` | `6144` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | `"piggies-reporting"` | no |
| <a name="input_node"></a> [node](#input\_node) | Preferred PVE node for VM placement (default pve-003 per cluster capacity audit). | `string` | `"pve-003"` | no |
| <a name="input_snippet_datastore"></a> [snippet\_datastore](#input\_snippet\_datastore) | Shared NFS datastore for cloud-init snippets. | `string` | `"truenas-nfs-media"` | no |
| <a name="input_ssh_public_key"></a> [ssh\_public\_key](#input\_ssh\_public\_key) | SSH public key injected into cloud-init (required when manage=true). | `string` | `""` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | HA-capable shared storage for VM disk (truenas-nfs-main). | `string` | n/a | yes |
| <a name="input_superset_port"></a> [superset\_port](#input\_superset\_port) | n/a | `number` | `8088` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | n/a | `list(string)` | <pre>[<br/>  "project-piggies-reporting",<br/>  "role-bi-superset",<br/>  "env-lab"<br/>]</pre> | no |
| <a name="input_template_node"></a> [template\_node](#input\_template\_node) | PVE node hosting template\_vm\_id (9000 lives on pve-001). | `string` | `"pve-001"` | no |
| <a name="input_template_vm_id"></a> [template\_vm\_id](#input\_template\_vm\_id) | Cloud-init Debian 13 template VMID. | `number` | `9000` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | `235` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | n/a |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | n/a |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized QEMU guest request (stub or live). |
| <a name="output_reporting"></a> [reporting](#output\_reporting) | Stable identity + LAN endpoints for Piggies K8s integration. |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | n/a |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

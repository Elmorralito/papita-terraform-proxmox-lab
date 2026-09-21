# misc-core

Composed module for lab **core misc** services. Ships a **PostgreSQL LXC** with fixed sizing:

| Spec | Value |
|------|--------|
| CPU | 2 |
| RAM | 4 GiB |
| Disk | 128 GiB |
| HA | enrolled (`ha_group`, shared storage) |
| Network | static LAN + gateway from facts |
| NIC FW | enabled (egress policy enforced on edge) |

Wraps [`../lxc-guest`](../lxc-guest). PostgreSQL packages are **not** installed by Terraform — see `postgres` output for bootstrap intent.

<!-- BEGIN_TF_DOCS -->
misc-core — lab “core” misc services.
Default asset: HA PostgreSQL LXC on LAN (2 CPU / 4 GiB / 128 GiB).

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.9.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.73.0 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_postgres_lxc"></a> [postgres\_lxc](#module\_postgres\_lxc) | ../lxc-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_ha_group"></a> [ha\_group](#input\_ha\_group) | n/a | `string` | n/a | yes |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN address as CIDR (host bits + mask matching lan). | `string` | `"172.16.20.10/16"` | no |
| <a name="input_lan_cidr"></a> [lan\_cidr](#input\_lan\_cidr) | Used to validate ipv4\_address is inside the lab LAN. | `string` | n/a | yes |
| <a name="input_lan_gateway"></a> [lan\_gateway](#input\_lan\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | n/a | `bool` | `false` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | `"misc-core-postgres"` | no |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | n/a | `string` | `null` | no |
| <a name="input_postgres_port"></a> [postgres\_port](#input\_postgres\_port) | n/a | `number` | `5432` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | Must be HA-capable shared storage (truenas-nfs-main). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | n/a | `list(string)` | <pre>[<br/>  "project=misc-core",<br/>  "role=postgres",<br/>  "env=lab"<br/>]</pre> | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | `230` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | n/a |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
| <a name="output_postgres"></a> [postgres](#output\_postgres) | PostgreSQL intent (install is post-create; not done by Terraform). |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | n/a |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

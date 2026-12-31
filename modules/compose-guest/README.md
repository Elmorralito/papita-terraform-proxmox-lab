# compose-guest

Thin Compose guest profile over `lxc-guest` or `qemu-guest`.

Stub by default (`manage=false`). LXC guests get `nesting`. Terraform leaves `keyctl` unset because Proxmox allows that flag only for `root@pam`; enable it after create as a separate approved root action. `lxc-guest` ignores later `keyctl` drift so a root enable does not plan a revert the API token cannot apply. HA is restart-in-place (`max_relocate=0`) with `power-*` and `fw-*` tags. Bootstrap stays in the golden template.

`lxc-guest` tracks `operating_system`. `ignore_changes` on that block is rejected so template pin changes stay visible in the Terraform plan.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_lxc"></a> [lxc](#module\_lxc) | ../lxc-guest | n/a |
| <a name="module_qemu"></a> [qemu](#module\_qemu) | ../qemu-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `2` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `32` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "192.0.2.1"<br/>]</pre> | no |
| <a name="input_firewall_group"></a> [firewall\_group](#input\_firewall\_group) | PVE firewall security group attached in P1 (edge, app, stateful, hatchet, runner, monitor). | `string` | n/a | yes |
| <a name="input_guest_kind"></a> [guest\_kind](#input\_guest\_kind) | lxc for CT-SMM and LXC services; qemu for PIGGIES\_PROD. | `string` | `"lxc"` | no |
| <a name="input_guest_template"></a> [guest\_template](#input\_guest\_template) | Pinned golden template: LXC vztmpl volume id, or unused when qemu uses template\_vmid. | `string` | `null` | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | n/a | `list(string)` | `null` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | n/a | `string` | `"dhcp"` | no |
| <a name="input_ipv4_gateway"></a> [ipv4\_gateway](#input\_ipv4\_gateway) | n/a | `string` | `null` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the guest through the inner module. | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `2048` | no |
| <a name="input_mtu"></a> [mtu](#input\_mtu) | Optional network interface MTU for LXC guests (e.g. 1450 for VXLAN EVPN VNets). | `number` | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | n/a | yes |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_power"></a> [power](#input\_power) | Power class tag: core, daytime or on-demand. | `string` | `"daytime"` | no |
| <a name="input_protection"></a> [protection](#input\_protection) | Enable Proxmox delete/destroy protection on the guest. | `bool` | `false` | no |
| <a name="input_ssh_public_keys"></a> [ssh\_public\_keys](#input\_ssh\_public\_keys) | n/a | `list(string)` | `[]` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | Node-local storage for Compose guests (local-lvm). | `string` | `"local-lvm"` | no |
| <a name="input_tags"></a> [tags](#input\_tags) | n/a | `list(string)` | `[]` | no |
| <a name="input_template_vmid"></a> [template\_vmid](#input\_template\_vmid) | QEMU clone source VMID when guest\_kind=qemu and manage=true. | `number` | `null` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_firewall_group"></a> [firewall\_group](#output\_firewall\_group) | n/a |
| <a name="output_guest_kind"></a> [guest\_kind](#output\_guest\_kind) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Inner module plan for this Compose guest. |
| <a name="output_power"></a> [power](#output\_power) | n/a |
<!-- END_TF_DOCS -->

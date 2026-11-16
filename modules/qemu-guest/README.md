# qemu-guest

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.122.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.122.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_virtual_environment_vm.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_clone_vmid"></a> [clone\_vmid](#input\_clone\_vmid) | Template/source VMID to full-clone when manage=true. | `number` | `null` | no |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `2` | no |
| <a name="input_description"></a> [description](#input\_description) | n/a | `string` | `"Managed by papita-terraform-proxmox-lab"` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `32` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create proxmox\_virtual\_environment\_vm (requires clone\_vmid). | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `2048` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | n/a | yes |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_started"></a> [started](#input\_started) | n/a | `bool` | `true` | no |
| <a name="input_stop_on_destroy"></a> [stop\_on\_destroy](#input\_stop\_on\_destroy) | Force-stop (not ACPI shutdown) the VM before destroy/replace. Required for hung guests. | `bool` | `true` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | n/a | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Proxmox guest tags (alphanumeric, '.', '\_', '-' only; no '='). | `list(string)` | `[]` | no |
| <a name="input_timeout_stop_vm"></a> [timeout\_stop\_vm](#input\_timeout\_stop\_vm) | Seconds to wait for VM stop during destroy/replace. | `number` | `300` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized guest request (stub or live). |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | Created VM id when manage=true. |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

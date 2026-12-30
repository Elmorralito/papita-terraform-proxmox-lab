# qemu-guest

<!-- BEGIN_TF_DOCS -->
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

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_haresource.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/haresource) | resource |
| [proxmox_harule.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/harule) | resource |
| [proxmox_virtual_environment_vm.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_agent_enabled"></a> [agent\_enabled](#input\_agent\_enabled) | Enable QEMU guest agent (true for template 9000 debian-13-genericcloud clones). | `bool` | `false` | no |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_clone_datastore_id"></a> [clone\_datastore\_id](#input\_clone\_datastore\_id) | Target datastore for full clone. | `string` | `null` | no |
| <a name="input_clone_node_name"></a> [clone\_node\_name](#input\_clone\_node\_name) | Source node hosting clone\_vmid template when cloning across nodes. | `string` | `null` | no |
| <a name="input_clone_vmid"></a> [clone\_vmid](#input\_clone\_vmid) | Template/source VMID to full-clone when manage=true. | `number` | `null` | no |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `2` | no |
| <a name="input_cpu_type"></a> [cpu\_type](#input\_cpu\_type) | n/a | `string` | `"x86-64-v2-AES"` | no |
| <a name="input_description"></a> [description](#input\_description) | n/a | `string` | `"Managed by papita-terraform-proxmox-lab"` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `32` | no |
| <a name="input_dns_domain"></a> [dns\_domain](#input\_dns\_domain) | n/a | `string` | `null` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_firewall"></a> [firewall](#input\_firewall) | Enable PVE host firewall on the VM NIC. | `bool` | `true` | no |
| <a name="input_floating_memory_mb"></a> [floating\_memory\_mb](#input\_floating\_memory\_mb) | Optional virtio-balloon minimum (floating) memory floor in MiB for dynamic RAM scaling (e.g. 6144 min -> 12288 dedicated max). | `number` | `null` | no |
| <a name="input_ha_enabled"></a> [ha\_enabled](#input\_ha\_enabled) | Enroll VM in Proxmox HA when manage=true. | `bool` | `false` | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | Ordered PVE nodes for HA node-affinity rule when ha\_enabled=true (first node has highest priority). | `list(string)` | `null` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static IPv4 CIDR on LAN (e.g. 172.16.20.12/16), or "dhcp". | `string` | `"dhcp"` | no |
| <a name="input_ipv4_gateway"></a> [ipv4\_gateway](#input\_ipv4\_gateway) | IPv4 gateway; required when ipv4\_address is static. | `string` | `null` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create proxmox\_virtual\_environment\_vm (requires clone\_vmid). | `bool` | `false` | no |
| <a name="input_max_relocate"></a> [max\_relocate](#input\_max\_relocate) | HA max\_relocate when ha\_enabled. Use 0 for node-local storage (e.g. local-lvm) so HA restarts in place and never attempts a migration. | `number` | `3` | no |
| <a name="input_max_restart"></a> [max\_restart](#input\_max\_restart) | HA max\_restart when ha\_enabled. | `number` | `3` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | Dedicated (maximum ceiling) memory in MiB. | `number` | `2048` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | n/a | yes |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_protection"></a> [protection](#input\_protection) | Enable Proxmox delete/destroy protection on the VM. | `bool` | `false` | no |
| <a name="input_started"></a> [started](#input\_started) | n/a | `bool` | `true` | no |
| <a name="input_stop_on_destroy"></a> [stop\_on\_destroy](#input\_stop\_on\_destroy) | Force-stop (not ACPI shutdown) the VM before destroy/replace. Required for hung guests. | `bool` | `true` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | n/a | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Proxmox guest tags (alphanumeric, '.', '\_', '-' only; no '='). | `list(string)` | `[]` | no |
| <a name="input_timeout_stop_vm"></a> [timeout\_stop\_vm](#input\_timeout\_stop\_vm) | Seconds to wait for VM stop during destroy/replace. | `number` | `300` | no |
| <a name="input_user_data_file_id"></a> [user\_data\_file\_id](#input\_user\_data\_file\_id) | Optional cloud-init snippet volume id on truenas-nfs-media. | `string` | `null` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | HA resource id when enrolled. |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | HA node-affinity rule name when enrolled. |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized guest request (stub or live). |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | Created VM id when manage=true. |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

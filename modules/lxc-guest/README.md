# lxc-guest

Reusable Proxmox LXC guest module (`bpg/proxmox` ~> 0.113). Mirrors `qemu-guest`: **stub by default** (`manage=false`); live create when `manage=true` plus `ostemplate`.

## Live create requirements

| Input | Notes |
|-------|--------|
| `ostemplate` | PVE volume id, e.g. `truenas-nfs-media:vztmpl/debian-13-standard_….tar.zst` |
| `storage` | Use shared HA storage (`truenas-nfs-main`) if `ha_enabled` |
| `ha_nodes` | Cluster node list for HA node-affinity when `ha_enabled` (PVE 9+) |
| `nesting` | Set `true` for Docker-in-LXC / nested containers (default `false`) |
| Static LAN | Set `ipv4_address` CIDR + `ipv4_gateway` from cluster facts |

## Firewall / egress

`firewall=true` only **enables** the PVE host firewall flag on the CT NIC. Actual “LAN OK, WAN deny except package updates” rules live on **pfSense** (and/or cluster FW) — not in this module.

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
| [proxmox_virtual_environment_container.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_container) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `2` | no |
| <a name="input_description"></a> [description](#input\_description) | n/a | `string` | `"Managed by papita-terraform-proxmox-lab"` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `32` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_firewall"></a> [firewall](#input\_firewall) | Enable PVE host firewall on the CT NIC (rules enforced elsewhere / on host). | `bool` | `true` | no |
| <a name="input_ha_enabled"></a> [ha\_enabled](#input\_ha\_enabled) | Enroll CT in Proxmox HA when manage=true. | `bool` | `false` | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | PVE nodes for HA node-affinity when ha\_enabled (PVE 9+; replaces legacy ha\_group). | `list(string)` | `null` | no |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static IPv4 CIDR on LAN (e.g. 172.16.20.10/16), or "dhcp". | `string` | `"dhcp"` | no |
| <a name="input_ipv4_gateway"></a> [ipv4\_gateway](#input\_ipv4\_gateway) | IPv4 gateway; required when ipv4\_address is static. Omit for dhcp. | `string` | `null` | no |
| <a name="input_keyctl"></a> [keyctl](#input\_keyctl) | Enable LXC keyctl (needed with nesting for Docker-in-LXC). Unset (null) when false to keep existing guests unchanged. Live keyctl drift is ignored because only root@pam can change the flag. | `bool` | `false` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create proxmox\_virtual\_environment\_container (requires ostemplate). | `bool` | `false` | no |
| <a name="input_max_relocate"></a> [max\_relocate](#input\_max\_relocate) | HA max\_relocate when ha\_enabled. Use 0 for node-local storage (e.g. local-lvm) so HA restarts in place and never attempts a migration. null keeps the provider default. | `number` | `null` | no |
| <a name="input_max_restart"></a> [max\_restart](#input\_max\_restart) | HA max\_restart when ha\_enabled. | `number` | `10` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `2048` | no |
| <a name="input_mtu"></a> [mtu](#input\_mtu) | Optional LXC network interface MTU (e.g. 1450 for VXLAN EVPN VNets). null keeps Proxmox default (1500). | `number` | `null` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | n/a | yes |
| <a name="input_nesting"></a> [nesting](#input\_nesting) | Enable LXC nesting (required for Docker-in-LXC and many OCI runtimes). | `bool` | `false` | no |
| <a name="input_nic_name"></a> [nic\_name](#input\_nic\_name) | n/a | `string` | `"eth0"` | no |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_os_type"></a> [os\_type](#input\_os\_type) | n/a | `string` | `"debian"` | no |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | LXC template volume id when manage=true (e.g. truenas-nfs-media:vztmpl/debian-13-standard\_13.6-1\_amd64.tar.zst). | `string` | `null` | no |
| <a name="input_protection"></a> [protection](#input\_protection) | Enable Proxmox delete/destroy protection on the CT. | `bool` | `false` | no |
| <a name="input_ssh_public_keys"></a> [ssh\_public\_keys](#input\_ssh\_public\_keys) | Public keys for the CT root account via cloud-init style user\_account. Empty keeps today's behaviour (no user\_account block). | `list(string)` | `[]` | no |
| <a name="input_start_on_boot"></a> [start\_on\_boot](#input\_start\_on\_boot) | PVE start-on-boot flag. Keep true for production guests; set false for throwaway sandbox guests. | `bool` | `true` | no |
| <a name="input_started"></a> [started](#input\_started) | n/a | `bool` | `true` | no |
| <a name="input_startup"></a> [startup](#input\_startup) | PVE startup order and delays (power controller / boot ordering). null keeps today's behaviour (no startup block). | <pre>object({<br/>    order      = optional(number)<br/>    up_delay   = optional(number)<br/>    down_delay = optional(number)<br/>  })</pre> | `null` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | PVE storage for rootfs. Use HA-capable shared storage (e.g. truenas-nfs-main) when ha\_enabled. | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | Proxmox guest tags (alphanumeric, '.', '\_', '-' only; no '='). | `list(string)` | `[]` | no |
| <a name="input_timeout_delete"></a> [timeout\_delete](#input\_timeout\_delete) | Seconds allowed for CT destroy/replace. BPG always force-stops (ForceStop) before<br/>delete; this budget must exceed the PVE shutdown+force window (provider uses timeout-5). | `number` | `300` | no |
| <a name="input_unprivileged"></a> [unprivileged](#input\_unprivileged) | n/a | `bool` | `true` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | HA resource id when enrolled. |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized LXC guest request (stub or live). |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | Created container id when manage=true. |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

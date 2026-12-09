# k8s-monitor

Composed module for a **Debian LXC** that hosts external Kubernetes monitoring
(Prometheus + Grafana + Alertmanager via Docker Compose).

Terraform creates/enrols the CT (nesting, HA, static LAN). Compose and K8s scrape
RBAC live under `stacks/k8s-monitor/addons/` and are applied **after** TF apply.

| Item | Default |
|------|---------|
| VMID | 231 |
| LAN | `172.16.20.11/16` |
| CPU / RAM / disk | 4 / 8 GiB / 64 GiB |
| Nesting | enabled (Docker-in-LXC) |
| HA | node-affinity on `ha_nodes` |

## Live create

Requires `manage=true` and `ostemplate` (PVE vztmpl volume id), same as `lxc-guest`.

<!-- BEGIN_TF_DOCS -->
k8s-monitor — Debian LXC for external Prometheus + Alertmanager
(Docker Compose under stacks/k8s-monitor/addons/; Grafana on QDevice 172.16.0.99).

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
| <a name="module_guest"></a> [guest](#module\_guest) | ../lxc-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `4` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `64` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | PVE nodes for HA node-affinity (PVE 9+; replaces legacy ha\_group). | `list(string)` | n/a | yes |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN address as CIDR (host bits + mask matching lan). | `string` | `"172.16.20.11/16"` | no |
| <a name="input_lan_cidr"></a> [lan\_cidr](#input\_lan\_cidr) | Used to validate ipv4\_address is inside the lab LAN. | `string` | n/a | yes |
| <a name="input_lan_gateway"></a> [lan\_gateway](#input\_lan\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the Proxmox Debian LXC (requires ostemplate). | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `8192` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | `"k8s-monitor"` | no |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | LXC template volume id when manage=true (e.g. truenas-nfs-media:vztmpl/debian-13-standard\_….tar.zst). | `string` | `null` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | HA-capable shared storage for rootfs (truenas-nfs-main). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | n/a | `list(string)` | <pre>[<br/>  "project-k8s-monitor",<br/>  "role-observability",<br/>  "env-lab"<br/>]</pre> | no |
| <a name="input_timeout_delete"></a> [timeout\_delete](#input\_timeout\_delete) | n/a | `number` | `300` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | `231` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | n/a |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | n/a |
| <a name="output_monitor"></a> [monitor](#output\_monitor) | Stable identity + LAN endpoints for operators. |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized LXC guest request (stub or live). |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | n/a |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

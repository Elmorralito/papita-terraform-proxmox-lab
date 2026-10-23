# k8s-api-lb

HAProxy + Keepalived pair for the Kubernetes API VIP on Proxmox VE 9.

| Default | Stub (`manage=false`) — no Proxmox API calls |
| Live | Requires shared `snippets` datastore, cloud-init template, SSH key |
| HA | `proxmox_haresource` + `proxmox_harule` (not legacy `hagroup`) |

Apply before control-plane VMs. Verify VIP accepts TCP 6443 after CP kube-apiserver is up.

<!-- BEGIN_TF_DOCS -->
Kubernetes API load-balancer pair (HAProxy + Keepalived) for Proxmox VE 9.

Stub by default (manage=false). Live create requires shared snippets datastore,
cloud-init template, and SSH key. Uses proxmox\_haresource + proxmox\_harule
(not legacy hagroup).

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.117.0 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.117.0 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_haresource.lb](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/haresource) | resource |
| [proxmox_harule.lb](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/harule) | resource |
| [proxmox_virtual_environment_file.lb_cloud_init](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_vm.lb](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_vip"></a> [api\_vip](#input\_api\_vip) | n/a | `string` | n/a | yes |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | `"vmbr0"` | no |
| <a name="input_control_plane_nodes"></a> [control\_plane\_nodes](#input\_control\_plane\_nodes) | n/a | <pre>list(object({<br/>    name = string<br/>    ip   = string<br/>  }))</pre> | n/a | yes |
| <a name="input_dns_domain"></a> [dns\_domain](#input\_dns\_domain) | n/a | `string` | n/a | yes |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | n/a | yes |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | PVE nodes for HA node-affinity (PVE 9+). | `list(string)` | n/a | yes |
| <a name="input_load_balancers"></a> [load\_balancers](#input\_load\_balancers) | n/a | <pre>map(object({<br/>    pve_node  = string<br/>    vm_id     = number<br/>    ip        = string<br/>    priority  = number<br/>    cpu_cores = optional(number, 2)<br/>    memory_mb = optional(number, 2048)<br/>  }))</pre> | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create LB VMs, snippets, and PVE 9 HA resources. Default stub for CI. | `bool` | `false` | no |
| <a name="input_network_interface"></a> [network\_interface](#input\_network\_interface) | Guest NIC name for Keepalived VIP (Ubuntu cloud images use eth0). | `string` | `"eth0"` | no |
| <a name="input_node_cidr"></a> [node\_cidr](#input\_node\_cidr) | n/a | `number` | `16` | no |
| <a name="input_node_gateway"></a> [node\_gateway](#input\_node\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_snippet_datastore"></a> [snippet\_datastore](#input\_snippet\_datastore) | Shared datastore with content type snippets (required when manage=true). | `string` | `null` | no |
| <a name="input_snippet_upload_node"></a> [snippet\_upload\_node](#input\_snippet\_upload\_node) | Node used only to upload shared NFS snippets (any cluster member with the store mounted). | `string` | `"pve-001"` | no |
| <a name="input_ssh_public_key"></a> [ssh\_public\_key](#input\_ssh\_public\_key) | Injected into k8sadmin. Required when manage=true. | `string` | `""` | no |
| <a name="input_template_node"></a> [template\_node](#input\_template\_node) | Proxmox node that holds the template VM config (required for cross-node clone). | `string` | `"pve-001"` | no |
| <a name="input_template_vm_id"></a> [template\_vm\_id](#input\_template\_vm\_id) | Cloud-init Linux template VMID (required when manage=true). | `number` | `null` | no |
| <a name="input_vm_datastore"></a> [vm\_datastore](#input\_vm\_datastore) | Shared datastore for cloned VM disks (HA-capable). | `string` | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_ids"></a> [ha\_resource\_ids](#output\_ha\_resource\_ids) | n/a |
| <a name="output_kubernetes_api_endpoint"></a> [kubernetes\_api\_endpoint](#output\_kubernetes\_api\_endpoint) | Stable VIP:port for kubeadm controlPlaneEndpoint. |
| <a name="output_load_balancer_vm_ips"></a> [load\_balancer\_vm\_ips](#output\_load\_balancer\_vm\_ips) | Static IP addresses of the two API load-balancer VMs. |
| <a name="output_planned"></a> [planned](#output\_planned) | Normalized LB plan (stub or live). |
<!-- END_TF_DOCS -->

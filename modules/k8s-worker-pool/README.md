# k8s-worker-pool

Worker VMs scaled by adding/removing keys in `workers` map, then Terraform apply + kubeadm join.

Not Cluster Autoscaler — IaC-driven scale-out only. Stub when `manage=false`.

<!-- BEGIN_TF_DOCS -->
Scalable Kubernetes worker VM pool for Proxmox VE 9.
Scale by adding/removing map keys in var.workers (Terraform apply + kubeadm join).
Does not run Cluster Autoscaler.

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
| [proxmox_haresource.worker](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/haresource) | resource |
| [proxmox_harule.worker](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/harule) | resource |
| [proxmox_virtual_environment_file.worker_cloud_init](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_file) | resource |
| [proxmox_virtual_environment_vm.worker](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_vm) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_api_dns_name"></a> [api\_dns\_name](#input\_api\_dns\_name) | API DNS name written into guest /etc/hosts. | `string` | n/a | yes |
| <a name="input_api_vip"></a> [api\_vip](#input\_api\_vip) | Kubernetes API VIP for /etc/hosts (controlPlaneEndpoint DNS). | `string` | n/a | yes |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | `"vmbr0"` | no |
| <a name="input_dns_domain"></a> [dns\_domain](#input\_dns\_domain) | n/a | `string` | n/a | yes |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | n/a | yes |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | n/a | `list(string)` | n/a | yes |
| <a name="input_kubernetes_apt_minor"></a> [kubernetes\_apt\_minor](#input\_kubernetes\_apt\_minor) | n/a | `string` | `"v1.32"` | no |
| <a name="input_kubernetes_version"></a> [kubernetes\_version](#input\_kubernetes\_version) | n/a | `string` | `"v1.32.0"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create worker VMs and PVE 9 HA resources. | `bool` | `false` | no |
| <a name="input_max_relocate"></a> [max\_relocate](#input\_max\_relocate) | Proxmox HA max\_relocate for worker VMs (0 prevents relocating a 20 GiB worker onto a host already running another 20 GiB worker). | `number` | `3` | no |
| <a name="input_node_cidr"></a> [node\_cidr](#input\_node\_cidr) | n/a | `number` | `16` | no |
| <a name="input_node_gateway"></a> [node\_gateway](#input\_node\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_snippet_datastore"></a> [snippet\_datastore](#input\_snippet\_datastore) | n/a | `string` | `null` | no |
| <a name="input_snippet_upload_node"></a> [snippet\_upload\_node](#input\_snippet\_upload\_node) | Node used only to upload shared NFS snippets. | `string` | `"pve-001"` | no |
| <a name="input_ssh_public_key"></a> [ssh\_public\_key](#input\_ssh\_public\_key) | n/a | `string` | `""` | no |
| <a name="input_template_node"></a> [template\_node](#input\_template\_node) | Proxmox node that holds the template VM config (required for cross-node clone). | `string` | `"pve-001"` | no |
| <a name="input_template_vm_id"></a> [template\_vm\_id](#input\_template\_vm\_id) | n/a | `number` | `null` | no |
| <a name="input_vm_datastore"></a> [vm\_datastore](#input\_vm\_datastore) | n/a | `string` | n/a | yes |
| <a name="input_workers"></a> [workers](#input\_workers) | n/a | <pre>map(object({<br/>    pve_node  = string<br/>    vm_id     = number<br/>    ip        = string<br/>    cpu_cores = optional(number, 4)<br/>    memory_mb = optional(number, 8192)<br/>  }))</pre> | n/a | yes |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ha_resource_ids"></a> [ha\_resource\_ids](#output\_ha\_resource\_ids) | n/a |
| <a name="output_planned"></a> [planned](#output\_planned) | n/a |
| <a name="output_worker_count"></a> [worker\_count](#output\_worker\_count) | n/a |
| <a name="output_worker_vm_ips"></a> [worker\_vm\_ips](#output\_worker\_vm\_ips) | n/a |
<!-- END_TF_DOCS -->

# infra

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_api_lb"></a> [api\_lb](#module\_api\_lb) | ../../../modules/k8s-api-lb | n/a |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_control_plane"></a> [control\_plane](#module\_control\_plane) | ../../../modules/k8s-control-plane | n/a |
| <a name="module_workers"></a> [workers](#module\_workers) | ../../../modules/k8s-worker-pool | n/a |

## Resources

| Name | Type |
| ---- | ---- |
| [terraform_remote_state.papita_lab](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/data-sources/remote_state) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cp_max_relocate"></a> [cp\_max\_relocate](#input\_cp\_max\_relocate) | Proxmox HA max\_relocate for control-plane VMs (0 for node-local storage such as local-lvm). | `number` | `0` | no |
| <a name="input_cp_vm_datastore"></a> [cp\_vm\_datastore](#input\_cp\_vm\_datastore) | Datastore for Kubernetes control-plane VMs (local-lvm keeps etcd off NFS). | `string` | `"local-lvm"` | no |
| <a name="input_hub_state_bucket"></a> [hub\_state\_bucket](#input\_hub\_state\_bucket) | n/a | `string` | `"papita-project-tfstate-946033678981-us-east-2-an"` | no |
| <a name="input_hub_state_key"></a> [hub\_state\_key](#input\_hub\_state\_key) | n/a | `string` | `"proxmox-lab/lab/terraform.tfstate"` | no |
| <a name="input_kubernetes_apt_minor"></a> [kubernetes\_apt\_minor](#input\_kubernetes\_apt\_minor) | n/a | `string` | `"v1.32"` | no |
| <a name="input_kubernetes_version"></a> [kubernetes\_version](#input\_kubernetes\_version) | n/a | `string` | `"v1.32.0"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create K8s LB/CP/worker VMs on Proxmox. Requires ops blockers cleared. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_ssh_private_key_file"></a> [proxmox\_ssh\_private\_key\_file](#input\_proxmox\_ssh\_private\_key\_file) | PEM private key path matching ssh\_public\_key. Null skips file-based SSH (CI stub). | `string` | `null` | no |
| <a name="input_proxmox_ssh_username"></a> [proxmox\_ssh\_username](#input\_proxmox\_ssh\_username) | SSH user for bpg/proxmox snippet/file uploads (API token alone is not enough). | `string` | `"root"` | no |
| <a name="input_sizing_profile"></a> [sizing\_profile](#input\_sizing\_profile) | CPU/RAM overlay for full-cluster vs emergency keep-pair fallback.<br/>full — 3-node default: 1x CP (4c/4G on pve-001 local-lvm) + 2x 20 GiB workers (pve-003, pve-004).<br/>energy-save — keep-pair fallback (pve-004 offline): 1x CP + worker-01 only; worker-02 omitted. | `string` | `"full"` | no |
| <a name="input_snippet_datastore"></a> [snippet\_datastore](#input\_snippet\_datastore) | Override snippets datastore. Null uses spoke\_contract.k8s.snippet\_datastore. | `string` | `null` | no |
| <a name="input_ssh_public_key"></a> [ssh\_public\_key](#input\_ssh\_public\_key) | Operator SSH public key for k8sadmin. Empty → load from ssh\_public\_key\_file when manage=true. | `string` | `""` | no |
| <a name="input_ssh_public_key_file"></a> [ssh\_public\_key\_file](#input\_ssh\_public\_key\_file) | Path to an SSH public key file used when ssh\_public\_key is empty. | `string` | `"/home/nkwn/.ssh/id_ed25519.pub"` | no |
| <a name="input_template_vm_id"></a> [template\_vm\_id](#input\_template\_vm\_id) | Override cloud-init template VMID. Null uses spoke\_contract.k8s.template\_vm\_id. | `number` | `null` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Use spoke\_contract.fixture.json instead of AWS S3 remote state. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Read hub spoke\_contract from AWS S3. | `bool` | `false` | no |
| <a name="input_worker_max_relocate"></a> [worker\_max\_relocate](#input\_worker\_max\_relocate) | Proxmox HA max\_relocate for worker VMs (0 on 3-node clusters prevents relocating a 20 GiB worker onto a host already running another 20 GiB worker). | `number` | `0` | no |
| <a name="input_workers_override"></a> [workers\_override](#input\_workers\_override) | Optional worker map override for scale-out experiments. Null uses contract defaults. pve\_node is ignored; placement is round-robin over cluster nodes. | <pre>map(object({<br/>    pve_node  = optional(string)<br/>    vm_id     = number<br/>    ip        = string<br/>    cpu_cores = optional(number, 4)<br/>    memory_mb = optional(number, 8192)<br/>  }))</pre> | `null` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ansible_inventory"></a> [ansible\_inventory](#output\_ansible\_inventory) | Ansible-oriented inventory object (groups k8s\_api\_lb, k8s\_control\_plane, k8s\_workers). |
| <a name="output_bootstrap"></a> [bootstrap](#output\_bootstrap) | Hints for the out-of-band kubeadm bootstrap stage. |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_contract_version"></a> [contract\_version](#output\_contract\_version) | n/a |
| <a name="output_ingress_vip_reserved"></a> [ingress\_vip\_reserved](#output\_ingress\_vip\_reserved) | Reserved for MetalLB/ingress — never reuse as API VIP. |
| <a name="output_inventory_hosts"></a> [inventory\_hosts](#output\_inventory\_hosts) | Flat host map (name → ansible\_host / role / vmid / pve\_node) for scripts. |
| <a name="output_kubernetes_api_endpoint"></a> [kubernetes\_api\_endpoint](#output\_kubernetes\_api\_endpoint) | n/a |
| <a name="output_kubernetes_control_plane_endpoint"></a> [kubernetes\_control\_plane\_endpoint](#output\_kubernetes\_control\_plane\_endpoint) | n/a |
| <a name="output_ops_blockers"></a> [ops\_blockers](#output\_ops\_blockers) | Must clear before manage=true. |
| <a name="output_planned_api_lb"></a> [planned\_api\_lb](#output\_planned\_api\_lb) | n/a |
| <a name="output_planned_control_plane"></a> [planned\_control\_plane](#output\_planned\_control\_plane) | n/a |
| <a name="output_planned_workers"></a> [planned\_workers](#output\_planned\_workers) | n/a |
| <a name="output_sizing_profile"></a> [sizing\_profile](#output\_sizing\_profile) | Active CPU/RAM profile: full (3-node default: 1x CP + 2x 20 GiB workers) or energy-save (keep-pair fallback). |
| <a name="output_worker_count"></a> [worker\_count](#output\_worker\_count) | n/a |
<!-- END_TF_DOCS -->

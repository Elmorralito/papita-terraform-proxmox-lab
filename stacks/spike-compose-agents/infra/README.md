# infra

<!-- BEGIN_TF_DOCS -->
Throwaway guest for the app-delivery spike (docs/research/compose-gitops-agent-spike.md).
Sandbox band only, node-local storage, destroyed after the spike.
T15 places the guest on the first non-entry HA member and enrolls restart-in-place
HA (`max_relocate=0`) so a node-loss drill does not take down the entry node.
manage=false (default) creates nothing. First spike uses the stock Debian 13 vztmpl.
Terraform sets nesting only: Proxmox allows keyctl changes solely for root@pam.
Enable keyctl on the throwaway guest after create, as a separate approved action.
lxc-guest ignores later keyctl drift so that root action does not plan a revert.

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
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_spike_ct"></a> [spike\_ct](#module\_spike\_ct) | ../../../modules/lxc-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_cores"></a> [cores](#input\_cores) | n/a | `number` | `2` | no |
| <a name="input_disk_gb"></a> [disk\_gb](#input\_disk\_gb) | n/a | `number` | `16` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the spike LXC on Proxmox (requires ostemplate and an approved plan). | `bool` | `false` | no |
| <a name="input_memory_mb"></a> [memory\_mb](#input\_memory\_mb) | n/a | `number` | `2048` | no |
| <a name="input_ostemplate"></a> [ostemplate](#input\_ostemplate) | LXC template volume id. Default is the stock Debian 13 vztmpl used for the first spike; pin the golden template later. | `string` | `"truenas-nfs-media:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_sandbox_pr"></a> [sandbox\_pr](#input\_sandbox\_pr) | Sandbox number; selects VMID 850-899 and a sandbox IP. Default 1 is the H1 throwaway guest. | `number` | `1` | no |
| <a name="input_sandbox_vmid"></a> [sandbox\_vmid](#input\_sandbox\_vmid) | Optional explicit sandbox VMID (850-899). | `number` | `null` | no |
| <a name="input_ssh_public_keys"></a> [ssh\_public\_keys](#input\_ssh\_public\_keys) | Public keys for root on the spike CT. | `list(string)` | `[]` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
<!-- END_TF_DOCS -->

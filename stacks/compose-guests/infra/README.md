# infra

<!-- BEGIN_TF_DOCS -->
Compose app guests. Reads connectors/compose.clients.registry.yaml and filters
on var.env (D6). Honour var.manage: fixture plans keep the default false (no API
writes); Terraformer apply passes the registry apply\_manage. An entry with
manage: false stays a stub even when the stack manages.
Guests attach the app security group when var.attach\_app\_group is true.
Preprod is out of scope.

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
| <a name="module_app_firewall"></a> [app\_firewall](#module\_app\_firewall) | ../../../modules/pve-guest-firewall | n/a |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_guest"></a> [guest](#module\_guest) | ../../../modules/compose-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attach_app_group"></a> [attach\_app\_group](#input\_attach\_app\_group) | When true with manage, attach the app security group to each managed LXC guest. Set false only to detach. | `bool` | `true` | no |
| <a name="input_env"></a> [env](#input\_env) | Registry env filter (D6). Preprod is out of scope. | `string` | `"prod"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the registry guests whose entry has manage: true. Fixture plans keep false; Terraformer apply passes the registry apply\_manage. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_attach_pinned"></a> [attach\_pinned](#output\_attach\_pinned) | n/a |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | n/a |
| <a name="output_manage_pinned"></a> [manage\_pinned](#output\_manage\_pinned) | n/a |
| <a name="output_planned_attachments"></a> [planned\_attachments](#output\_planned\_attachments) | n/a |
| <a name="output_planned_guests"></a> [planned\_guests](#output\_planned\_guests) | n/a |
| <a name="output_registry_keys"></a> [registry\_keys](#output\_registry\_keys) | n/a |
<!-- END_TF_DOCS -->

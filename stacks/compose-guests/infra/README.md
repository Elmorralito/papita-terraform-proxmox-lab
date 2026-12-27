# infra

<!-- BEGIN_TF_DOCS -->
Compose app guests (H2 stub). Reads connectors/compose.clients.registry.yaml
and filters on var.env (D6). clients is empty until VMID/IP/node/template pin.
manage is pinned false: Terraformer apply sets TF\_VAR\_manage=true, and H2
must stay a no-op. P1 will honour var.manage after an approved plan.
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
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../../modules/cluster-facts | n/a |
| <a name="module_guest"></a> [guest](#module\_guest) | ../../../modules/compose-guest | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_env"></a> [env](#input\_env) | Registry env filter (D6). Preprod is out of scope. | `string` | `"prod"` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | Honoured only after P1. H2 pins create off so Terraformer apply cannot create guests. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Accepted for Terraformer spoke plans; unused while the stack stays a stub. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | n/a |
| <a name="output_manage_pinned"></a> [manage\_pinned](#output\_manage\_pinned) | n/a |
| <a name="output_planned_guests"></a> [planned\_guests](#output\_planned\_guests) | n/a |
| <a name="output_registry_keys"></a> [registry\_keys](#output\_registry\_keys) | n/a |
<!-- END_TF_DOCS -->

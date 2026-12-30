# infra

<!-- BEGIN_TF_DOCS -->
CT-HATCHET (P1c). Pins golden template 0.1.1, VMID, and LAN address.
Honour var.manage: fixture plans keep the default false (no API writes);
Terraformer apply passes the registry apply\_manage.
Window 2 attaches the hatchet group and renders the rehearsal Compose and Caddy
configs (../config). The live DB/keyset move stays a later window.
K8s hatchet-lite remains the live engine.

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
| <a name="module_hatchet"></a> [hatchet](#module\_hatchet) | ../../../modules/compose-guest | n/a |
| <a name="module_hatchet_firewall"></a> [hatchet\_firewall](#module\_hatchet\_firewall) | ../../../modules/pve-guest-firewall | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attach_hatchet_group"></a> [attach\_hatchet\_group](#input\_attach\_hatchet\_group) | When true with manage, attach the hatchet security group (443 from named sources) to CT-HATCHET. Window 2 turns it on; set false only to detach. | `bool` | `true` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, manage CT-HATCHET from golden template 0.1.1. Default false keeps fixture plans offline. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Accepted for Terraformer spoke plans; live apply uses remote state. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_attach_pinned"></a> [attach\_pinned](#output\_attach\_pinned) | n/a |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | n/a |
| <a name="output_manage_pinned"></a> [manage\_pinned](#output\_manage\_pinned) | n/a |
| <a name="output_planned_attachments"></a> [planned\_attachments](#output\_planned\_attachments) | n/a |
| <a name="output_planned_caddyfile"></a> [planned\_caddyfile](#output\_planned\_caddyfile) | n/a |
| <a name="output_planned_compose"></a> [planned\_compose](#output\_planned\_compose) | n/a |
| <a name="output_planned_compose_prod"></a> [planned\_compose\_prod](#output\_planned\_compose\_prod) | n/a |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | n/a |
| <a name="output_planned_hosts"></a> [planned\_hosts](#output\_planned\_hosts) | n/a |
<!-- END_TF_DOCS -->

# infra

P1 edge-gw stack for CT-EDGE-A/B. Pins golden template `0.1.1`, VMIDs, and LAN
addresses. Fixture plans keep `manage=false`. `attach_edge_group` defaults true
so later applies keep the live edge group. Terraformer apply honours
`manage=true` for the guests. Caddy and Keepalived templates live in
`stacks/edge-gw/config`. P1b Caddy uses a wildcard cert and proxies to the
Envoy public gateway LAN VIP. Set `attach_edge_group=false` only to detach.
The relay flip stays a later gate. CI live plans and dispatch-apply keep attach on unless `attach_edge_group=false`.

<!-- BEGIN_TF_DOCS -->
edge-gw CT-EDGE-A/B (P1). Pins golden template 0.1.1, VMID, and LAN address.
Honour var.manage: fixture/PR plans keep the default false (no API writes);
Terraformer apply sets TF\_VAR\_manage=true and keeps the two guests.
Caddy and Keepalived templates live under stacks/edge-gw/config.
Guest SG attach defaults on so later applies keep the live edge group.
Set attach\_edge\_group=false only for an approved detach. The relay flip
lands in a later window.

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
| <a name="module_edge"></a> [edge](#module\_edge) | ../../../modules/compose-guest | n/a |
| <a name="module_edge_firewall"></a> [edge\_firewall](#module\_edge\_firewall) | ../../../modules/pve-guest-firewall | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attach_edge_group"></a> [attach\_edge\_group](#input\_attach\_edge\_group) | When true with manage, attach the edge security group to CT 260/261. Default true keeps the live attach. Set false only to detach. | `bool` | `true` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, manage CT-EDGE-A/B from golden template 0.1.1. Default false keeps fixture plans offline. | `bool` | `false` | no |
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
| <a name="output_planned_guests"></a> [planned\_guests](#output\_planned\_guests) | n/a |
| <a name="output_planned_keepalived"></a> [planned\_keepalived](#output\_planned\_keepalived) | n/a |
| <a name="output_planned_vip"></a> [planned\_vip](#output\_planned\_vip) | n/a |
<!-- END_TF_DOCS -->

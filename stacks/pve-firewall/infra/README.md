# infra

PVE cluster security groups for Compose-on-PVE (P1). Creates `edge`, `app`,
`stateful`, `hatchet`, `runner`, and `monitor` and attaches them to nothing.
`hatchet` accepts 443 only from K8s nodes, the Compose /24 band, the tailnet and
the tailnet subnet routers (main router and backup OpenWrt Pi, which SNAT tailnet
traffic); `stateful` (CT-PG) is 5432 only.
Fixture plans keep `manage=false`. Terraformer apply passes the registry
`apply_manage` and updates the six groups. Guest attachment lives in
`stacks/edge-gw` (`attach_edge_group` defaults true after the approved attach)
and `stacks/hatchet`. Cluster firewall enable stays in `papita-proxmox-lab`.

<!-- BEGIN_TF_DOCS -->
PVE cluster security groups (P1). Creates edge, app, stateful, hatchet, runner,
monitor and attaches them to nothing. Guest attachment lives in stacks/edge-gw
and stacks/hatchet, gated until a later approved apply.
Honour var.manage: fixture/PR plans keep the default false (no API writes);
Terraformer apply sets TF\_VAR\_manage=true and updates the unattached groups.
Cluster firewall enable stays in papita-proxmox-lab (R3).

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
| <a name="module_firewall"></a> [firewall](#module\_firewall) | ../../../modules/pve-firewall | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create the five cluster security groups and attach them to nothing. Default false keeps fixture plans offline. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | n/a | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Accepted for Terraformer spoke plans; live apply uses remote state. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | n/a |
| <a name="output_manage_pinned"></a> [manage\_pinned](#output\_manage\_pinned) | n/a |
| <a name="output_planned_groups"></a> [planned\_groups](#output\_planned\_groups) | n/a |
<!-- END_TF_DOCS -->

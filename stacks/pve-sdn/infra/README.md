# infra

<!-- BEGIN_TF_DOCS -->
PVE SDN EVPN overlay stack (P2c).
Creates BGP-EVPN controller (evpnlab, ASN 65000), EVPN VXLAN zone (zpapita,
MTU 1450, UDP 4789), and tier VNets (vnrunner, vnapp, vndb, vnlab, plus
optional canary vntest) over the unmanaged TP-Link LS1005G underlay.

Honour var.manage: PR/fixture plans keep default false (no API writes);
Terraformer apply sets TF\_VAR\_manage=true and applies SDN cluster-wide.
Existing guests on vmbr0 are unaffected until migrated in Phases 2-4.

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
| <a name="module_sdn"></a> [sdn](#module\_sdn) | ../../../modules/pve-sdn | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_enable_canary_vnet"></a> [enable\_canary\_vnet](#input\_enable\_canary\_vnet) | When true, include vntest (10.20.99.0/24) for Phase 1 cross-node VXLAN/MTU validation. | `bool` | `false` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create/update Proxmox SDN EVPN resources. Default false keeps PR plans offline. | `bool` | `false` | no |
| <a name="input_proxmox_api_token"></a> [proxmox\_api\_token](#input\_proxmox\_api\_token) | n/a | `string` | `null` | no |
| <a name="input_proxmox_endpoint"></a> [proxmox\_endpoint](#input\_proxmox\_endpoint) | Proxmox VE API endpoint URL (set via TF\_VAR\_proxmox\_endpoint in CI). | `string` | `null` | no |
| <a name="input_proxmox_insecure"></a> [proxmox\_insecure](#input\_proxmox\_insecure) | Disable TLS verification for Proxmox API (keep false; opt-in only for local self-signed endpoints). | `bool` | `false` | no |
| <a name="input_use_fixture"></a> [use\_fixture](#input\_use\_fixture) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `true` | no |
| <a name="input_use_remote_state"></a> [use\_remote\_state](#input\_use\_remote\_state) | Accepted for Terraformer spoke plans; this stack reads cluster-facts locally. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_ci_mode"></a> [ci\_mode](#output\_ci\_mode) | Terraformer mode metadata for plan inspection. |
| <a name="output_manage_pinned"></a> [manage\_pinned](#output\_manage\_pinned) | Whether SDN resources are managed in this plan. |
| <a name="output_planned_sdn"></a> [planned\_sdn](#output\_planned\_sdn) | Normalized EVPN controller, zone, and VNet configuration. |
| <a name="output_vnet_ids"></a> [vnet\_ids](#output\_vnet\_ids) | Sorted list of configured VNet IDs. |
<!-- END_TF_DOCS -->

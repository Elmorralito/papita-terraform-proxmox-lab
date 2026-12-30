# pve-sdn

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.125.2 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_sdn_applier.this](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/sdn_applier) | resource |
| [proxmox_sdn_controller_evpn.this](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/sdn_controller_evpn) | resource |
| [proxmox_sdn_subnet.subnet](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/sdn_subnet) | resource |
| [proxmox_sdn_vnet.vnet](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/sdn_vnet) | resource |
| [proxmox_sdn_zone_evpn.this](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/sdn_zone_evpn) | resource |
| [terraform_data.sdn_config_digest](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_advertise_subnets"></a> [advertise\_subnets](#input\_advertise\_subnets) | Advertise VNet subnets in EVPN. | `bool` | `true` | no |
| <a name="input_asn"></a> [asn](#input\_asn) | Private BGP ASN for the EVPN controller (64512-65534). | `number` | `65000` | no |
| <a name="input_controller_id"></a> [controller\_id](#input\_controller\_id) | Proxmox SDN EVPN controller ID (1-8 lowercase alphanumeric chars). | `string` | `"evpnlab"` | no |
| <a name="input_exit_nodes"></a> [exit\_nodes](#input\_exit\_nodes) | PVE node names acting as EVPN L3 exit nodes. | `list(string)` | `[]` | no |
| <a name="input_exit_nodes_local_routing"></a> [exit\_nodes\_local\_routing](#input\_exit\_nodes\_local\_routing) | Enable local routing on EVPN exit nodes so hosts/underlay can reach overlay subnets. | `bool` | `true` | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, manage Proxmox VE SDN resources via API. Default false keeps PR plans offline. | `bool` | `false` | no |
| <a name="input_mtu"></a> [mtu](#input\_mtu) | Overlay MTU (1450 accounts for 50-byte VXLAN overhead on 1500-byte Ethernet). | `number` | `1450` | no |
| <a name="input_peers"></a> [peers](#input\_peers) | PVE cluster node underlay IPv4 addresses for BGP-EVPN peering. | `list(string)` | n/a | yes |
| <a name="input_primary_exit_node"></a> [primary\_exit\_node](#input\_primary\_exit\_node) | Primary EVPN exit node (avoids asymmetric routing when multiple exit nodes exist). | `string` | `null` | no |
| <a name="input_vnets"></a> [vnets](#input\_vnets) | Map of VNet ID (2-8 lowercase alphanumeric chars) to VNI tag and L3 subnet settings. | <pre>map(object({<br/>    tag           = number<br/>    alias         = optional(string, "")<br/>    cidr          = string<br/>    gateway       = string<br/>    snat          = optional(bool, false)<br/>    isolate_ports = optional(bool, false)<br/>  }))</pre> | n/a | yes |
| <a name="input_vrf_vxlan"></a> [vrf\_vxlan](#input\_vrf\_vxlan) | L3 VRF VXLAN VNI tag for the EVPN zone. | `number` | `10000` | no |
| <a name="input_zone_id"></a> [zone\_id](#input\_zone\_id) | Proxmox SDN EVPN zone ID (2-8 lowercase alphanumeric chars; Linux VRF name limit). | `string` | `"zpapita"` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_managed_vnet_ids"></a> [managed\_vnet\_ids](#output\_managed\_vnet\_ids) | VNet IDs created when manage=true; empty while stubbed. |
| <a name="output_planned_sdn"></a> [planned\_sdn](#output\_planned\_sdn) | Normalized SDN EVPN controller, zone, and VNet plan (stub or live). |
| <a name="output_vnet_ids"></a> [vnet\_ids](#output\_vnet\_ids) | Sorted list of configured VNet IDs. |
<!-- END_TF_DOCS -->

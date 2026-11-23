# lab

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.123.1 |

## Providers

No providers.

## Modules

| Name | Source | Version |
| ---- | ------ | ------- |
| <a name="module_cluster_facts"></a> [cluster\_facts](#module\_cluster\_facts) | ../../modules/cluster-facts | n/a |

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_last_verified"></a> [last\_verified](#input\_last\_verified) | ISO date of last ARCHITECTURE / MCP confirm baked into facts. | `string` | `"2026-09-19"` | no |
| <a name="input_live_reconciled"></a> [live\_reconciled](#input\_live\_reconciled) | Set true only after proxmox-ve + truenas MCP confirm matches locals. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | n/a |
| <a name="output_entry_node"></a> [entry\_node](#output\_entry\_node) | n/a |
| <a name="output_ha"></a> [ha](#output\_ha) | n/a |
| <a name="output_meta"></a> [meta](#output\_meta) | n/a |
| <a name="output_network"></a> [network](#output\_network) | n/a |
| <a name="output_nodes"></a> [nodes](#output\_nodes) | n/a |
| <a name="output_qdevice"></a> [qdevice](#output\_qdevice) | External QDevice host (not TrueNAS). |
| <a name="output_spoke_contract"></a> [spoke\_contract](#output\_spoke\_contract) | Primary remote-state payload for app/service repos. |
| <a name="output_storage_ids"></a> [storage\_ids](#output\_storage\_ids) | Shared PVE storage IDs: main / media / logs. |
| <a name="output_storage_local"></a> [storage\_local](#output\_storage\_local) | Per-node local storage IDs (not shared). |
| <a name="output_truenas"></a> [truenas](#output\_truenas) | n/a |
| <a name="output_unmanaged_guests"></a> [unmanaged\_guests](#output\_unmanaged\_guests) | Inventory only — not created or updated by this root. |
| <a name="output_vmid_bands"></a> [vmid\_bands](#output\_vmid\_bands) | n/a |
<!-- END_TF_DOCS -->

# cluster-facts

<!-- BEGIN_TF_DOCS -->
Pure facts for cluster pvecm-oldtimers.
Encodes papita-proxmox-lab/docs/ARCHITECTURE.md — no Proxmox resources.
Does not create, import, or manage guests (no recreate risk).

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |

## Providers

No providers.

## Modules

No modules.

## Resources

No resources.

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_architecture_source"></a> [architecture\_source](#input\_architecture\_source) | Human-readable pointer to the ops architecture doc this module encodes. | `string` | `"papita-proxmox-lab/docs/ARCHITECTURE.md (snapshot 2026-12-04)"` | no |
| <a name="input_last_verified"></a> [last\_verified](#input\_last\_verified) | Date of last live confirm (docs or MCP). Update after Tailscale/MCP reconcile. | `string` | `"2026-12-26"` | no |
| <a name="input_live_reconciled"></a> [live\_reconciled](#input\_live\_reconciled) | True only after MCP/docs reconcile. Keep false until re-confirmed. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_cluster_name"></a> [cluster\_name](#output\_cluster\_name) | Proxmox cluster name. |
| <a name="output_compose_edge"></a> [compose\_edge](#output\_compose\_edge) | Compose edge-gw VIP, prefix, CT-EDGE-A/B addresses, and Envoy public gateway LAN VIP. |
| <a name="output_compose_hatchet"></a> [compose\_hatchet](#output\_compose\_hatchet) | Compose CT-HATCHET hostname, VMID, prefix, and LAN address. |
| <a name="output_entry_node"></a> [entry\_node](#output\_entry\_node) | Preferred entry / deploy target node. |
| <a name="output_ha"></a> [ha](#output\_ha) | HA group name, node order, auto-enroll flag, shared-disk storage. |
| <a name="output_k8s"></a> [k8s](#output\_k8s) | Planned Kubernetes HA topology (IPs, VMIDs, ops blockers). Additive to spoke\_contract. |
| <a name="output_meta"></a> [meta](#output\_meta) | Provenance: architecture source, verify date, reconcile flag. |
| <a name="output_network"></a> [network](#output\_network) | LAN/WAN/Tailscale CIDRs and bridge names. |
| <a name="output_nodes"></a> [nodes](#output\_nodes) | Map of node name → ring0 address and role. |
| <a name="output_placement_nodes"></a> [placement\_nodes](#output\_placement\_nodes) | Nodes that currently host live guests. Separate from HA membership. |
| <a name="output_qdevice"></a> [qdevice](#output\_qdevice) | External QDevice host (not TrueNAS). |
| <a name="output_spoke_contract"></a> [spoke\_contract](#output\_spoke\_contract) | Stable bundle spokes should prefer via remote state (contract v1). |
| <a name="output_storage_ids"></a> [storage\_ids](#output\_storage\_ids) | Convenience map of shared PVE storage IDs from TrueNAS NFS. |
| <a name="output_storage_local"></a> [storage\_local](#output\_storage\_local) | Per-node local storage IDs (not shared). |
| <a name="output_truenas"></a> [truenas](#output\_truenas) | TrueNAS host, pool, NFS exports → PVE storage IDs. |
| <a name="output_unmanaged_guests"></a> [unmanaged\_guests](#output\_unmanaged\_guests) | Existing guests tracked as inventory only (MVP does not manage them). |
| <a name="output_vmid_bands"></a> [vmid\_bands](#output\_vmid\_bands) | Recommended VMID ranges for infra vs app spokes. |
<!-- END_TF_DOCS -->

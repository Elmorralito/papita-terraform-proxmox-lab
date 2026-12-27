# pve-firewall

Compose-on-PVE security groups (`edge`, `app`, `stateful`, `runner`, `monitor`).

Stub by default (`manage=false`). The module records the planned groups and makes
no Proxmox API calls. `manage=true` creates cluster security groups and attaches
them to nothing. Guest attachment is a later P1 step after a shown plan.
Cluster firewall options stay in `papita-proxmox-lab`.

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

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_virtual_environment_cluster_firewall_security_group.group](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_cluster_firewall_security_group) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_groups"></a> [groups](#input\_groups) | Named security groups. Defaults cover edge, app, stateful, runner and monitor. | <pre>map(object({<br/>    comment = optional(string, "")<br/>    rules = optional(list(object({<br/>      action  = string<br/>      type    = string<br/>      dest    = optional(string)<br/>      dport   = optional(string)<br/>      proto   = optional(string)<br/>      source  = optional(string)<br/>      comment = optional(string, "")<br/>    })), [])<br/>  }))</pre> | <pre>{<br/>  "app": {<br/>    "comment": "App guest: LAN DNS, CT-PG, CT-HATCHET, registry pulls"<br/>  },<br/>  "edge": {<br/>    "comment": "Public or tailnet ingress on 443 only"<br/>  },<br/>  "monitor": {<br/>    "comment": "CT-MON: scrape targets on the LAN"<br/>  },<br/>  "runner": {<br/>    "comment": "CT-RUNNER: SSH from CI, registry and package egress"<br/>  },<br/>  "stateful": {<br/>    "comment": "CT-PG and CT-HATCHET: app guests only"<br/>  }<br/>}</pre> | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create PVE cluster security groups. Stacks pin this false until an approved P1 plan. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_group_names"></a> [group\_names](#output\_group\_names) | Sorted firewall group names. |
| <a name="output_managed_group_names"></a> [managed\_group\_names](#output\_managed\_group\_names) | Security groups created when manage=true; empty while stubbed. |
| <a name="output_planned_groups"></a> [planned\_groups](#output\_planned\_groups) | Normalized firewall groups (stub or live). |
<!-- END_TF_DOCS -->

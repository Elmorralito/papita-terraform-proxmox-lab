# pve-firewall

Compose-on-PVE security groups (`edge`, `app`, `stateful`, `runner`, `monitor`).

Stub by default (`manage=false`). H1 records the planned groups and makes no Proxmox API calls. `manage=true` is rejected until a shown P1 plan is approved. Cluster firewall options stay in `papita-proxmox-lab`.

<!-- BEGIN_TF_DOCS -->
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
| <a name="input_groups"></a> [groups](#input\_groups) | Named security groups. Defaults cover edge, app, stateful, runner and monitor. | <pre>map(object({<br/>    comment = optional(string, "")<br/>    rules = optional(list(object({<br/>      action  = string<br/>      type    = string<br/>      dest    = optional(string)<br/>      dport   = optional(string)<br/>      proto   = optional(string)<br/>      source  = optional(string)<br/>      comment = optional(string, "")<br/>    })), [])<br/>  }))</pre> | <pre>{<br/>  "app": {<br/>    "comment": "App guest: LAN DNS, CT-PG, CT-HATCHET, registry pulls"<br/>  },<br/>  "edge": {<br/>    "comment": "Public or tailnet ingress on 443 only"<br/>  },<br/>  "monitor": {<br/>    "comment": "CT-MON: scrape targets on the LAN"<br/>  },<br/>  "runner": {<br/>    "comment": "CT-RUNNER: SSH from CI, registry and package egress"<br/>  },<br/>  "stateful": {<br/>    "comment": "CT-PG and CT-HATCHET: app guests only"<br/>  }<br/>}</pre> | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create PVE firewall objects. H1 keeps this false. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_group_names"></a> [group\_names](#output\_group\_names) | Sorted firewall group names. |
| <a name="output_planned_groups"></a> [planned\_groups](#output\_planned\_groups) | Normalized firewall groups (stub or live). |
<!-- END_TF_DOCS -->

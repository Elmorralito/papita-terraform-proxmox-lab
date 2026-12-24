# pve-access

Per-environment Proxmox pools, groups, roles and API token ids for Compose guests.

Stub by default (`manage=false`). Token secrets are never written to outputs or this module. `manage=true` is rejected until a shown P1 plan is approved.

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
| <a name="input_environments"></a> [environments](#input\_environments) | One pool, group, role and API token id per environment. Token secrets are never stored here. | <pre>map(object({<br/>    pool     = string<br/>    group    = string<br/>    role     = string<br/>    token_id = string<br/>    comment  = optional(string, "")<br/>  }))</pre> | <pre>{<br/>  "prod": {<br/>    "comment": "Least-privilege API token id for prod Compose guests",<br/>    "group": "compose-prod",<br/>    "pool": "compose-prod",<br/>    "role": "ComposeGuestProd",<br/>    "token_id": "compose-prod"<br/>  }<br/>}</pre> | no |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, create PVE access objects. H1 keeps this false. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_planned_access"></a> [planned\_access](#output\_planned\_access) | Normalized access objects per environment (stub or live). Token secrets are not included. |
<!-- END_TF_DOCS -->

# pve-guest-firewall

Attach a cluster security group to Compose LXC guests.

Stub by default (`manage=false`, `attach=false`). Both flags must be true before
this module writes guest firewall options or rules. Cluster firewall enable stays
in `papita-proxmox-lab`. Console rollback is a later apply with `attach=false`.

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
| [proxmox_virtual_environment_firewall_options.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_firewall_options) | resource |
| [proxmox_virtual_environment_firewall_rules.guest](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_firewall_rules) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_attach"></a> [attach](#input\_attach) | When true with manage, attach the named security group to each guest. | `bool` | `false` | no |
| <a name="input_guests"></a> [guests](#input\_guests) | LXC guests to attach. Keys are stable guest ids. | <pre>map(object({<br/>    node_name    = string<br/>    container_id = number<br/>    group        = string<br/>  }))</pre> | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, the parent stack may talk to the Proxmox API. | `bool` | `false` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_attached_guest_ids"></a> [attached\_guest\_ids](#output\_attached\_guest\_ids) | Guest ids attached when manage and attach are both true. |
| <a name="output_planned_attachments"></a> [planned\_attachments](#output\_planned\_attachments) | Normalized guest firewall attachments (stub or live). |
<!-- END_TF_DOCS -->

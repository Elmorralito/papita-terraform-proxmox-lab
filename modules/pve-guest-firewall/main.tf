# Per-guest PVE firewall attach for Compose guests.
# manage=false or attach=false: plan only, no Proxmox API writes.
# Live attach requires both flags true. Cluster firewall enable stays in
# papita-proxmox-lab (R3). Console rollback is detach (attach=false apply).

variable "manage" {
  type        = bool
  description = "When true, the parent stack may talk to the Proxmox API."
  default     = false
}

variable "attach" {
  type        = bool
  description = "When true with manage, attach the named security group to each guest."
  default     = false
}

variable "guests" {
  type = map(object({
    node_name    = string
    container_id = number
    group        = string
  }))
  description = "LXC guests to attach. Keys are stable guest ids."
}

locals {
  live = var.manage && var.attach
  planned = {
    for name, guest in var.guests : name => {
      node_name    = guest.node_name
      container_id = guest.container_id
      group        = guest.group
      attached     = local.live
      phase        = local.live ? "live" : "stub"
    }
  }
}

resource "proxmox_virtual_environment_firewall_options" "guest" {
  for_each = local.live ? var.guests : {}

  node_name     = each.value.node_name
  container_id  = each.value.container_id
  enabled       = true
  dhcp          = false
  ipfilter      = false
  macfilter     = true
  ndp           = true
  input_policy  = "DROP"
  output_policy = "ACCEPT"
}

resource "proxmox_virtual_environment_firewall_rules" "guest" {
  for_each = local.live ? var.guests : {}

  node_name    = each.value.node_name
  container_id = each.value.container_id

  rule {
    security_group = each.value.group
    iface          = "net0"
    comment        = "Compose security group ${each.value.group}"
  }

  depends_on = [proxmox_virtual_environment_firewall_options.guest]
}

output "planned_attachments" {
  description = "Normalized guest firewall attachments (stub or live)."
  value       = local.planned
}

output "attached_guest_ids" {
  description = "Guest ids attached when manage and attach are both true."
  value       = sort(keys(proxmox_virtual_environment_firewall_rules.guest))
}

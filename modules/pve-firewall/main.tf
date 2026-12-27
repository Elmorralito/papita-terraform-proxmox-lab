# Cluster security groups for Compose-on-PVE.
# manage=false (default): planned groups only, no Proxmox API calls.
# manage=true: create cluster security groups and attach them to nothing.
# Guest attachment is a later P1 step. Cluster-level firewall options stay
# owned by papita-proxmox-lab (R3).

variable "manage" {
  type        = bool
  description = "When true, create PVE cluster security groups. Stacks pin this false until an approved P1 plan."
  default     = false
}

variable "groups" {
  type = map(object({
    comment = optional(string, "")
    rules = optional(list(object({
      action  = string
      type    = string
      dest    = optional(string)
      dport   = optional(string)
      proto   = optional(string)
      source  = optional(string)
      comment = optional(string, "")
    })), [])
  }))
  description = "Named security groups. Defaults cover edge, app, stateful, runner and monitor."
  default = {
    edge = {
      comment = "Public or tailnet ingress on 443 only"
    }
    app = {
      comment = "App guest: LAN DNS, CT-PG, CT-HATCHET, registry pulls"
    }
    stateful = {
      comment = "CT-PG and CT-HATCHET: app guests only"
    }
    runner = {
      comment = "CT-RUNNER: SSH from CI, registry and package egress"
    }
    monitor = {
      comment = "CT-MON: scrape targets on the LAN"
    }
  }

  validation {
    condition = alltrue([
      for name in keys(var.groups) : can(regex("^[a-z][a-z0-9_-]{0,17}$", name))
    ])
    error_message = "Each firewall group name must be 1-18 chars of lowercase [a-z][a-z0-9_-]; PVE lowercases names."
  }
}

locals {
  planned_groups = {
    for name, group in var.groups : name => {
      name    = name
      comment = group.comment
      rules   = group.rules
      managed = var.manage
      phase   = var.manage ? "live" : "stub"
    }
  }
}

resource "proxmox_virtual_environment_cluster_firewall_security_group" "group" {
  for_each = var.manage ? var.groups : {}

  name    = each.key
  comment = each.value.comment

  dynamic "rule" {
    for_each = each.value.rules
    content {
      action  = rule.value.action
      type    = rule.value.type
      dest    = rule.value.dest
      dport   = rule.value.dport
      proto   = rule.value.proto
      source  = rule.value.source
      comment = rule.value.comment
    }
  }
}

output "planned_groups" {
  description = "Normalized firewall groups (stub or live)."
  value       = local.planned_groups
}

output "group_names" {
  description = "Sorted firewall group names."
  value       = sort(keys(var.groups))
}

output "managed_group_names" {
  description = "Security groups created when manage=true; empty while stubbed."
  value       = sort(keys(proxmox_virtual_environment_cluster_firewall_security_group.group))
}

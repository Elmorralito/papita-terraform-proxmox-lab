# Cluster and guest firewall groups for Compose-on-PVE.
# Stub by default (manage=false): planned groups only, no Proxmox API calls.
# Live security groups attach in P1 after a shown plan and approval.
# Cluster-level firewall options stay owned by papita-proxmox-lab.

variable "manage" {
  type        = bool
  description = "When true, create PVE firewall objects. H1 keeps this false."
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
      for name in keys(var.groups) : can(regex("^[A-Za-z][A-Za-z0-9_-]{0,17}$", name))
    ])
    error_message = "Each firewall group name must be 1-18 chars of [A-Za-z][A-Za-z0-9_-]."
  }
}

check "h1_stub_only" {
  assert {
    condition     = !var.manage
    error_message = "pve-firewall manage=true is P1; keep manage=false until a shown plan is approved."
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

output "planned_groups" {
  description = "Normalized firewall groups (stub or live)."
  value       = local.planned_groups
}

output "group_names" {
  description = "Sorted firewall group names."
  value       = sort(keys(var.groups))
}

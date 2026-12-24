# Scoped Proxmox pools, groups, roles and tokens per environment.
# Stub by default (manage=false). Live ACL objects attach in P1 after approval.
# Tokens are never written to state outputs.

variable "manage" {
  type        = bool
  description = "When true, create PVE access objects. H1 keeps this false."
  default     = false
}

variable "environments" {
  type = map(object({
    pool     = string
    group    = string
    role     = string
    token_id = string
    comment  = optional(string, "")
  }))
  description = "One pool, group, role and API token id per environment. Token secrets are never stored here."
  default = {
    prod = {
      pool     = "compose-prod"
      group    = "compose-prod"
      role     = "ComposeGuestProd"
      token_id = "compose-prod"
      comment  = "Least-privilege API token id for prod Compose guests"
    }
  }

  validation {
    condition = alltrue([
      for env, spec in var.environments :
      can(regex("^[a-z][a-z0-9-]{0,39}$", env)) &&
      can(regex("^[A-Za-z][A-Za-z0-9._-]{0,39}$", spec.pool)) &&
      can(regex("^[A-Za-z][A-Za-z0-9._-]{0,39}$", spec.group)) &&
      can(regex("^[A-Za-z][A-Za-z0-9._-]{0,39}$", spec.role)) &&
      can(regex("^[A-Za-z][A-Za-z0-9._-]{0,39}$", spec.token_id))
    ])
    error_message = "Environment keys must be DNS labels; pool, group, role and token_id must be PVE identifiers."
  }
}

check "h1_stub_only" {
  assert {
    condition     = !var.manage
    error_message = "pve-access manage=true is P1; keep manage=false until a shown plan is approved."
  }
}

locals {
  planned_access = {
    for env, spec in var.environments : env => {
      env      = env
      pool     = spec.pool
      group    = spec.group
      role     = spec.role
      token_id = spec.token_id
      comment  = spec.comment
      managed  = var.manage
      phase    = var.manage ? "live" : "stub"
    }
  }
}

output "planned_access" {
  description = "Normalized access objects per environment (stub or live). Token secrets are not included."
  value       = local.planned_access
}

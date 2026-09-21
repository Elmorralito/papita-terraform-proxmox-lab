# Optional overrides when live MCP reconciliation differs from ARCHITECTURE defaults.
# Prefer leaving defaults and updating this module after a confirmed reconcile.

variable "architecture_source" {
  type        = string
  description = "Human-readable pointer to the ops architecture doc this module encodes."
  default     = "papita-proxmox-lab/docs/ARCHITECTURE.md (snapshot 2026-09-19)"
}

variable "last_verified" {
  type        = string
  description = "Date of last live confirm (docs or MCP). Update after Tailscale/MCP reconcile."
  default     = "2026-09-19"

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.last_verified))
    error_message = "last_verified must be YYYY-MM-DD."
  }
}

variable "live_reconciled" {
  type        = bool
  description = "True only after MCP/docs reconcile. Keep false until re-confirmed."
  default     = false
}

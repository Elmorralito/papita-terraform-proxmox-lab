variable "live_reconciled" {
  type        = bool
  description = "Set true only after proxmox-ve + truenas MCP confirm matches locals."
  default     = false

  validation {
    condition     = var.live_reconciled == false || can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.last_verified))
    error_message = "When live_reconciled is true, last_verified must be an ISO date YYYY-MM-DD."
  }
}

variable "last_verified" {
  type        = string
  description = "ISO date of last ARCHITECTURE / MCP confirm baked into facts."
  default     = "2026-09-19"

  validation {
    condition     = can(regex("^\\d{4}-\\d{2}-\\d{2}$", var.last_verified))
    error_message = "last_verified must be YYYY-MM-DD."
  }
}

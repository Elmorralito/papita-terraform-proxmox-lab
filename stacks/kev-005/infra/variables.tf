variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of AWS S3 remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from AWS S3. Mutually exclusive with use_fixture in practice."
  default     = false
}

variable "hub_state_bucket" {
  type    = string
  default = "papita-project-tfstate-946033678981-us-east-2-an"
}

variable "hub_state_key" {
  type    = string
  default = "proxmox-lab/lab/terraform.tfstate"
}

variable "proxmox_endpoint" {
  type    = string
  default = null
}

variable "manage" {
  type        = bool
  description = "When true, manage CT 234 (kev-005) on Proxmox. Import live CT 234 before setting true."
  default     = false
}

variable "ostemplate" {
  type        = string
  description = "LXC template volume id when manage=true."
  default     = "local:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst"
}

variable "node" {
  type        = string
  description = "Target Proxmox node hosting the GTX 1050 Mobile GPU."
  default     = "pve-005"
}

variable "storage" {
  type        = string
  description = "Local storage pool on pve-005 (non-HA, pinned to GPU host)."
  default     = "local-lvm"
}

variable "ipv4_address" {
  type        = string
  description = "Static IPv4 CIDR for the kev-005 LXC container on EVPN vnlab."
  default     = "10.20.40.14/24"
}

variable "cores" {
  type    = number
  default = 4
}

variable "memory_mb" {
  type    = number
  default = 8192
}

variable "disk_gb" {
  type    = number
  default = 32
}

variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of AWS S3 remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from AWS S3."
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
  description = "When true, create K8s LB/CP/worker VMs on Proxmox. Requires ops blockers cleared."
  default     = false
}

variable "ssh_public_key" {
  type        = string
  description = "Operator SSH public key for k8sadmin. Empty → load from ssh_public_key_file when manage=true."
  default     = ""
  sensitive   = true
}

variable "ssh_public_key_file" {
  type        = string
  description = "Path to an SSH public key file used when ssh_public_key is empty."
  default     = "/home/nkwn/.ssh/id_ed25519.pub"
}

variable "template_vm_id" {
  type        = number
  description = "Override cloud-init template VMID. Null uses spoke_contract.k8s.template_vm_id."
  default     = null
  nullable    = true
}

variable "snippet_datastore" {
  type        = string
  description = "Override snippets datastore. Null uses spoke_contract.k8s.snippet_datastore."
  default     = null
  nullable    = true
}

variable "kubernetes_version" {
  type    = string
  default = "v1.32.0"
}

variable "kubernetes_apt_minor" {
  type    = string
  default = "v1.32"
}

variable "workers_override" {
  type = map(object({
    pve_node  = optional(string)
    vm_id     = number
    ip        = string
    cpu_cores = optional(number, 4)
    memory_mb = optional(number, 8192)
  }))
  description = "Optional worker map override for scale-out experiments. Null uses contract defaults. pve_node is ignored; placement is round-robin over cluster nodes."
  default     = null
  nullable    = true
}

variable "sizing_profile" {
  type        = string
  description = <<-EOT
    CPU/RAM overlay for energy-save vs full-cluster.
    energy-save — fit keep-pair (2/4 PVE online); smaller CP/workers.
    full — maximize all four hypervisors when intentionally online.
    Default is energy-save so unattended Atlantis apply matches day-to-day
    keep-pair ops; use scale-capacity.sh out for full.
  EOT
  default     = "energy-save"

  validation {
    condition     = contains(["full", "energy-save"], var.sizing_profile)
    error_message = "sizing_profile must be \"full\" or \"energy-save\"."
  }
}

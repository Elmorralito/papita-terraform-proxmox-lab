variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of MinIO remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from MinIO."
  default     = false
}

variable "hub_state_bucket" {
  type    = string
  default = "papita-tfstate"
}

variable "hub_state_key" {
  type    = string
  default = "proxmox-lab/lab/terraform.tfstate"
}

variable "minio_endpoint" {
  type        = string
  description = "S3 API endpoint (Tailscale or LAN)."
  default     = "http://100.81.26.61:9000"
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
    pve_node  = string
    vm_id     = number
    ip        = string
    cpu_cores = optional(number, 4)
    memory_mb = optional(number, 8192)
  }))
  description = "Optional worker map override for scale-out experiments. Null uses contract defaults."
  default     = null
  nullable    = true
}

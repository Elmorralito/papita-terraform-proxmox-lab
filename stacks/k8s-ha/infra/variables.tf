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

variable "cp_vm_datastore" {
  type        = string
  description = "Datastore for Kubernetes control-plane VMs (local-lvm keeps etcd off NFS)."
  default     = "local-lvm"
}

variable "cp_max_relocate" {
  type        = number
  description = "Proxmox HA max_relocate for control-plane VMs (0 for node-local storage such as local-lvm)."
  default     = 0
}

variable "worker_max_relocate" {
  type        = number
  description = "Proxmox HA max_relocate for worker VMs (0 on 3-node clusters prevents relocating a 20 GiB worker onto a host already running another 20 GiB worker)."
  default     = 0

  validation {
    condition     = var.worker_max_relocate >= 0 && floor(var.worker_max_relocate) == var.worker_max_relocate
    error_message = "worker_max_relocate must be a non-negative integer."
  }
}

variable "sizing_profile" {
  type        = string
  description = <<-EOT
    CPU/RAM overlay for full-cluster vs emergency keep-pair fallback.
    full — 3-node default: 1x CP (4c/4G on pve-001 local-lvm) + 2x 20 GiB workers (pve-003, pve-004).
    energy-save — keep-pair fallback (pve-004 offline): 1x CP + worker-01 only; worker-02 omitted.
  EOT
  default     = "full"

  validation {
    condition     = contains(["full", "energy-save"], var.sizing_profile)
    error_message = "sizing_profile must be \"full\" or \"energy-save\"."
  }
}

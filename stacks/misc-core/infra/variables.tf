variable "use_fixture" {
  type        = bool
  description = "Use spoke_contract.fixture.json instead of MinIO remote state."
  default     = true
}

variable "use_remote_state" {
  type        = bool
  description = "Read hub spoke_contract from MinIO. Mutually exclusive with use_fixture in practice."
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
  description = "When true, pull OCI image and create the Postgres CT on Proxmox."
  default     = false
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN CIDR for the Postgres CT."
  default     = "172.16.20.10/16"
}

variable "postgres_oci_reference" {
  type        = string
  description = "Pinned official postgres OCI reference."
  default     = "docker.io/library/postgres:18"
}

variable "credential_rotation_epoch" {
  type        = number
  description = "Bump to regenerate POSTGRES_PASSWORD (see module credentials_rotation)."
  default     = 1
}

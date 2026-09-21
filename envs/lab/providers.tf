# Provider pinned in versions.tf for future guest modules.
# MVP has no proxmox_* resources — do not configure provider until then.
#
# When adding managed guests, create providers.tf with:
#
#   variable "proxmox_endpoint" {
#     type    = string
#     default = "https://172.16.0.101:8006/"
#   }
#   variable "proxmox_insecure" {
#     type    = bool
#     default = true
#   }
#   provider "proxmox" {
#     endpoint = var.proxmox_endpoint
#     insecure = var.proxmox_insecure
#     # api_token via PROXMOX_VE_API_TOKEN
#   }

run "piggies_db_defaults_are_hardened_and_isolated" {
  command = plan

  assert {
    condition     = output.planned_guest.vmid == 265
    error_message = "piggies-db must use VMID 265"
  }

  assert {
    condition     = output.planned_guest.cores == 4 && output.planned_guest.memory_mb == 8192 && output.planned_guest.disk_gb == 64
    error_message = "piggies-db must default to 4 vCPU, 8192 MiB RAM, 64 GiB disk"
  }

  assert {
    condition     = output.planned_guest.firewall == true && output.planned_guest.protection == true && output.planned_guest.ha_enabled == true
    error_message = "piggies-db must enable firewall, delete protection, and HA"
  }

  assert {
    condition     = output.planned_guest.ipv4_address == "172.16.20.65/16"
    error_message = "piggies-db must use static IP 172.16.20.65/16"
  }
}

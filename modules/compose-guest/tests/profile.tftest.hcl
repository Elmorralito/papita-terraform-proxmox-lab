# Offline tests with a mocked provider: stub profile, restart-in-place, Docker flags.
# Run: terraform init -backend=false && terraform test

mock_provider "proxmox" {}

variables {
  vmid           = 300
  name           = "ct-smm"
  node           = "node-a"
  bridge         = "vmbr0"
  firewall_group = "app"
  guest_template = "media:vztmpl/papita-compose-guest-0.tar.zst"
  ipv4_address   = "192.0.2.30/24"
  ipv4_gateway   = "192.0.2.1"
}

run "lxc_stub_sets_compose_profile" {
  command = plan

  assert {
    condition     = output.guest_kind == "lxc" && output.firewall_group == "app"
    error_message = "default guest_kind is lxc and firewall_group is recorded"
  }
  assert {
    condition     = output.planned_guest.nesting == true && output.planned_guest.managed == false
    error_message = "LXC Compose guests enable nesting and stay stubbed while manage=false"
  }
  assert {
    condition     = contains(output.planned_guest.tags, "power-daytime") && contains(output.planned_guest.tags, "fw-app")
    error_message = "power and firewall group must be tags"
  }
}

run "qemu_stub_is_restart_in_place" {
  command = plan

  variables {
    guest_kind     = "qemu"
    name           = "piggies-prod"
    firewall_group = "app"
    power          = "core"
    template_vmid  = 9000
  }

  assert {
    condition     = output.guest_kind == "qemu" && output.power == "core"
    error_message = "qemu profile records kind and power class"
  }
  assert {
    condition     = output.planned_guest.managed == false
    error_message = "qemu Compose guests stay stubbed while manage=false"
  }
  assert {
    condition     = output.planned_guest.protection == false
    error_message = "protection defaults to false unless explicitly enabled"
  }
}

run "lxc_enables_delete_protection_when_requested" {
  command = plan

  variables {
    name       = "piggies-prod"
    power      = "core"
    protection = true
  }

  assert {
    condition     = output.planned_guest.protection == true
    error_message = "protection=true must propagate to planned_guest"
  }
}

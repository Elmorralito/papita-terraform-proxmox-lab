/**
 * Scalable Kubernetes worker VM pool for Proxmox VE 9.
 * Scale by adding/removing map keys in var.workers (Terraform apply + kubeadm join).
 * Does not run Cluster Autoscaler.
 */

locals {
  # Prefer each guest's declared pve_node (highest priority), then other ha_nodes.
  ha_nodes_for = {
    for name, w in var.workers : name => {
      for idx, n in concat(
        [w.pve_node],
        [for x in var.ha_nodes : x if x != w.pve_node]
      ) : n => length(var.ha_nodes) - idx
    }
  }

  kubernetes_version_deb = replace(var.kubernetes_version, "v", "")

  planned = {
    for name, w in var.workers : name => {
      name         = name
      vmid         = w.vm_id
      node         = w.pve_node
      ip           = w.ip
      cpu_cores    = w.cpu_cores
      memory_mb    = w.memory_mb
      managed      = var.manage
      phase        = var.manage ? "live" : "stub"
      role         = "k8s-worker"
      ha_rule      = "k8s-worker-${w.vm_id}"
      ha_nodes     = var.ha_nodes
      vm_datastore = var.vm_datastore
      scale_note   = "Add map entries and re-apply; join via bootstrap pipeline."
    }
  }
}

check "distinct_worker_ips" {
  assert {
    condition     = length(toset([for w in values(var.workers) : w.ip])) == length(var.workers)
    error_message = "Each worker VM must have a distinct static IP address."
  }
}

check "distinct_worker_vmids" {
  assert {
    condition     = length(toset([for w in values(var.workers) : w.vm_id])) == length(var.workers)
    error_message = "Each worker VM must have a distinct VMID."
  }
}

check "manage_requires_template_and_snippets" {
  assert {
    condition = !var.manage || (
      var.template_vm_id != null &&
      var.snippet_datastore != null &&
      trimspace(var.ssh_public_key) != ""
    )
    error_message = "manage=true requires template_vm_id, snippet_datastore, and ssh_public_key."
  }
}

resource "proxmox_virtual_environment_file" "worker_cloud_init" {
  for_each = var.manage ? var.workers : {}

  content_type = "snippets"
  datastore_id = var.snippet_datastore
  node_name    = var.snippet_upload_node
  file_mode    = "0700"

  source_raw {
    # Keep snippet basename stable across the k8s- rename (avoid VM rebuilds).
    file_name = "${trimprefix(each.key, "k8s-")}-kubeadm-worker.yaml"
    data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
      hostname               = each.key
      ssh_public_key         = trimspace(var.ssh_public_key)
      kubernetes_apt_minor   = var.kubernetes_apt_minor
      kubernetes_version_deb = local.kubernetes_version_deb
      api_dns_name           = var.api_dns_name
      api_vip                = var.api_vip
      dns_domain             = var.dns_domain
    })
  }

  lifecycle {
    ignore_changes = [node_name]
  }
}

resource "proxmox_virtual_environment_vm" "worker" {
  for_each = var.manage ? var.workers : {}

  name        = each.key
  description = "Kubernetes worker node managed by Terraform"
  tags        = ["kubernetes", "worker", "terraform"]
  node_name   = each.value.pve_node
  vm_id       = each.value.vm_id
  on_boot     = true
  started     = true

  startup {
    order      = 2
    up_delay   = 30
    down_delay = 60
  }

  agent {
    enabled = true
    wait_for_ip {
      ipv4 = true
    }
  }

  clone {
    vm_id        = var.template_vm_id
    node_name    = var.template_node
    datastore_id = var.vm_datastore
    full         = true
  }

  cpu {
    cores = each.value.cpu_cores
    type  = "x86-64-v2-AES"
  }

  memory {
    dedicated = each.value.memory_mb
    floating  = each.value.memory_mb
  }

  network_device {
    bridge = var.bridge
    model  = "virtio"
  }

  initialization {
    datastore_id      = var.vm_datastore
    user_data_file_id = proxmox_virtual_environment_file.worker_cloud_init[each.key].id

    ip_config {
      ipv4 {
        address = "${each.value.ip}/${var.node_cidr}"
        gateway = var.node_gateway
      }
    }

    dns {
      servers = var.dns_servers
      domain  = var.dns_domain
    }
  }

  lifecycle {
    ignore_changes = [clone, initialization, node_name]
  }
}

resource "proxmox_haresource" "worker" {
  for_each = proxmox_virtual_environment_vm.worker

  resource_id  = "vm:${each.value.vm_id}"
  state        = "started"
  max_restart  = 10
  max_relocate = var.max_relocate
  comment      = "Kubernetes worker ${each.key}"

  depends_on = [proxmox_virtual_environment_vm.worker]
}

resource "proxmox_harule" "worker" {
  for_each = proxmox_haresource.worker

  rule      = "k8s-worker-${var.workers[each.key].vm_id}"
  type      = "node-affinity"
  comment   = "Kubernetes worker HA affinity (prefer ${var.workers[each.key].pve_node})"
  resources = [each.value.resource_id]
  nodes     = local.ha_nodes_for[each.key]
  strict    = false

  depends_on = [proxmox_haresource.worker]
}

output "planned" {
  value = local.planned
}

output "worker_vm_ips" {
  value = { for name, w in var.workers : name => w.ip }
}

output "worker_count" {
  value = length(var.workers)
}

output "ha_resource_ids" {
  value = { for k, r in proxmox_haresource.worker : k => r.resource_id }
}

/**
 * One or three stacked-etcd Kubernetes control-plane VMs for Proxmox VE 9.
 * Does NOT run kubeadm init/join — cloud-init only prepares the host.
 */

locals {
  # Prefer each guest's declared pve_node (highest priority), then other ha_nodes.
  ha_nodes_for = {
    for name, cp in var.control_planes : name => {
      for idx, n in concat(
        [cp.pve_node],
        [for x in var.ha_nodes : x if x != cp.pve_node]
      ) : n => length(var.ha_nodes) - idx
    }
  }

  kubernetes_version_deb = replace(var.kubernetes_version, "v", "")

  planned = {
    for name, cp in var.control_planes : name => {
      name         = name
      vmid         = cp.vm_id
      node         = cp.pve_node
      ip           = cp.ip
      cpu_cores    = cp.cpu_cores
      memory_mb    = cp.memory_mb
      managed      = var.manage
      phase        = var.manage ? "live" : "stub"
      role         = "k8s-control-plane"
      api_endpoint = "${var.api_dns_name}:${var.api_port}"
      ha_rule      = "k8s-cp-${cp.vm_id}"
      ha_nodes     = var.ha_nodes
      vm_datastore = var.vm_datastore
    }
  }
}

check "distinct_control_plane_hosts" {
  assert {
    condition     = length(toset([for cp in values(var.control_planes) : cp.pve_node])) == length(var.control_planes)
    error_message = "Each control-plane VM must initially be placed on a distinct Proxmox host."
  }
}

check "distinct_control_plane_ips" {
  assert {
    condition     = length(toset([for cp in values(var.control_planes) : cp.ip])) == length(var.control_planes)
    error_message = "Each control-plane VM must have a distinct static IP address."
  }
}

check "control_plane_names" {
  assert {
    condition     = alltrue([for k in keys(var.control_planes) : can(regex("^k8s-cp-[0-9]{2}$", k))]) && contains([1, 3], length(var.control_planes))
    error_message = "control_planes keys must match k8s-cp-XX (1 or 3 entries)."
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

resource "proxmox_virtual_environment_file" "control_plane_cloud_init" {
  for_each = var.manage ? var.control_planes : {}

  content_type = "snippets"
  datastore_id = var.snippet_datastore
  node_name    = var.snippet_upload_node
  file_mode    = "0700"

  source_raw {
    # Keep snippet basename stable across the k8s- rename (avoid VM rebuilds).
    file_name = "${trimprefix(each.key, "k8s-")}-kubeadm-control-plane.yaml"
    data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
      hostname               = each.key
      ip                     = each.value.ip
      ssh_public_key         = trimspace(var.ssh_public_key)
      kubernetes_apt_minor   = var.kubernetes_apt_minor
      kubernetes_version     = var.kubernetes_version
      kubernetes_version_deb = local.kubernetes_version_deb
      api_dns_name           = var.api_dns_name
      api_port               = var.api_port
      api_vip                = var.api_vip
      dns_domain             = var.dns_domain
      pod_subnet             = var.pod_subnet
      service_subnet         = var.service_subnet
    })
  }

  lifecycle {
    # Upload node is irrelevant on shared NFS; content updates must flow for durable templates.
    ignore_changes = [node_name]
  }
}

resource "proxmox_virtual_environment_vm" "control_plane" {
  for_each = var.manage ? var.control_planes : {}

  name        = each.key
  description = "Kubernetes control-plane and stacked-etcd node managed by Terraform"
  tags        = ["kubernetes", "control-plane", "etcd", "terraform"]
  node_name   = each.value.pve_node
  vm_id       = each.value.vm_id
  on_boot     = true
  started     = true

  startup {
    order      = 1
    up_delay   = 120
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
    user_data_file_id = proxmox_virtual_environment_file.control_plane_cloud_init[each.key].id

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

resource "proxmox_haresource" "control_plane" {
  for_each = proxmox_virtual_environment_vm.control_plane

  resource_id  = "vm:${each.value.vm_id}"
  state        = "started"
  max_restart  = 10
  max_relocate = var.max_relocate
  comment      = "Kubernetes stacked-etcd control plane ${each.key}"

  depends_on = [proxmox_virtual_environment_vm.control_plane]
}

resource "proxmox_harule" "control_plane" {
  for_each = proxmox_haresource.control_plane

  rule      = "k8s-cp-${var.control_planes[each.key].vm_id}"
  type      = "node-affinity"
  comment   = "Kubernetes control-plane HA affinity (prefer ${var.control_planes[each.key].pve_node})"
  resources = [each.value.resource_id]
  nodes     = local.ha_nodes_for[each.key]
  strict    = false

  depends_on = [proxmox_haresource.control_plane]
}

output "planned" {
  value = local.planned
}

output "kubernetes_control_plane_endpoint" {
  description = "Stable API endpoint for kubeadm init/join."
  value       = "${var.api_dns_name}:${var.api_port}"
}

output "control_plane_vm_ips" {
  value = { for name, cp in var.control_planes : name => cp.ip }
}

output "kubeadm_config_paths" {
  value = { for name in keys(var.control_planes) : name => "/etc/kubernetes/kubeadm-cluster.yaml" }
}

output "ha_resource_ids" {
  value = { for k, r in proxmox_haresource.control_plane : k => r.resource_id }
}

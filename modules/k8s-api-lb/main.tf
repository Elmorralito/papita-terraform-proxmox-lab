/**
 * Kubernetes API load-balancer pair (HAProxy + Keepalived) for Proxmox VE 9.
 *
 * Stub by default (manage=false). Live create requires shared snippets datastore,
 * cloud-init template, and SSH key. Uses proxmox_haresource + proxmox_harule
 * (not legacy hagroup).
 */

locals {
  load_balancer_peers = {
    for name, lb in var.load_balancers : name => one([
      for peer_name, peer in var.load_balancers : peer.ip if peer_name != name
    ])
  }

  # Prefer each guest's declared pve_node (highest priority), then other ha_nodes.
  # A shared cluster-wide ranking (pve-001 first) makes CRM pack everything onto one host.
  ha_nodes_for = {
    for name, lb in var.load_balancers : name => {
      for idx, n in concat(
        [lb.pve_node],
        [for x in var.ha_nodes : x if x != lb.pve_node]
      ) : n => length(var.ha_nodes) - idx
    }
  }

  planned = {
    for name, lb in var.load_balancers : name => {
      name         = name
      vmid         = lb.vm_id
      node         = lb.pve_node
      ip           = lb.ip
      priority     = lb.priority
      cpu_cores    = lb.cpu_cores
      memory_mb    = lb.memory_mb
      managed      = var.manage
      phase        = var.manage ? "live" : "stub"
      role         = "k8s-api-lb"
      api_vip      = var.api_vip
      ha_rule      = "k8s-api-lb-${lb.vm_id}"
      ha_nodes     = var.ha_nodes
      vm_datastore = var.vm_datastore
    }
  }
}

check "distinct_load_balancer_hosts" {
  assert {
    # 0 = kube-vip / external VIP (no dedicated LB VMs); else exactly two on distinct hosts.
    condition = (
      length(var.load_balancers) == 0 ||
      (length(var.load_balancers) == 2 && length(toset([for lb in values(var.load_balancers) : lb.pve_node])) == 2)
    )
    error_message = "load_balancers must be empty (kube-vip) or exactly two VMs on distinct Proxmox hosts."
  }
}

check "distinct_load_balancer_ips" {
  assert {
    condition = (
      length(var.load_balancers) == 0 ||
      (length(var.load_balancers) == 2 && length(toset([for lb in values(var.load_balancers) : lb.ip])) == 2)
    )
    error_message = "load_balancers must be empty or two VMs with distinct fixed IPs."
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

resource "proxmox_virtual_environment_file" "lb_cloud_init" {
  for_each = var.manage ? var.load_balancers : {}

  content_type = "snippets"
  datastore_id = var.snippet_datastore
  node_name    = var.snippet_upload_node
  file_mode    = "0700"

  source_raw {
    # Keep snippet basename stable across the k8s- rename (avoid VM rebuilds).
    file_name = "${trimprefix(each.key, "k8s-")}-k8s-api-lb.yaml"
    data = templatefile("${path.module}/templates/cloud-init.yaml.tftpl", {
      hostname            = each.key
      ssh_public_key      = trimspace(var.ssh_public_key)
      control_plane_nodes = var.control_plane_nodes
      network_interface   = var.network_interface
      priority            = each.value.priority
      ip                  = each.value.ip
      peer_ip             = local.load_balancer_peers[each.key]
      api_vip             = var.api_vip
    })
  }

  lifecycle {
    # Shared NFS: upload node churn must not rebuild files; content updates are allowed.
    ignore_changes = [node_name]
  }
}

resource "proxmox_virtual_environment_vm" "lb" {
  for_each = var.manage ? var.load_balancers : {}

  name        = each.key
  description = "Kubernetes API HAProxy and Keepalived node managed by Terraform"
  tags        = ["kubernetes", "api-loadbalancer", "terraform"]
  node_name   = each.value.pve_node
  vm_id       = each.value.vm_id
  on_boot     = true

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
    user_data_file_id = proxmox_virtual_environment_file.lb_cloud_init[each.key].id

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
    # Placement is reconciled via HA affinity + live migrate; cloud-init is first-boot only.
    ignore_changes = [initialization, node_name]
  }
}

resource "proxmox_haresource" "lb" {
  for_each = proxmox_virtual_environment_vm.lb

  # PVE 9+: do not set group — use harule node-affinity.
  resource_id  = "vm:${each.value.vm_id}"
  state        = "started"
  max_restart  = 3
  max_relocate = 3
  comment      = "Kubernetes API load balancer ${each.key}"

  depends_on = [proxmox_virtual_environment_vm.lb]
}

resource "proxmox_harule" "lb" {
  for_each = proxmox_haresource.lb

  rule      = "k8s-api-lb-${var.load_balancers[each.key].vm_id}"
  type      = "node-affinity"
  comment   = "Kubernetes API LB HA affinity (prefer ${var.load_balancers[each.key].pve_node})"
  resources = [each.value.resource_id]
  nodes     = local.ha_nodes_for[each.key]
  strict    = false

  depends_on = [proxmox_haresource.lb]
}

output "planned" {
  description = "Normalized LB plan (stub or live)."
  value       = local.planned
}

output "kubernetes_api_endpoint" {
  description = "Stable VIP:port for kubeadm controlPlaneEndpoint."
  value       = "${var.api_vip}:6443"
}

output "load_balancer_vm_ips" {
  description = "Static IP addresses of the two API load-balancer VMs."
  value       = { for name, lb in var.load_balancers : name => lb.ip }
}

output "ha_resource_ids" {
  value = { for k, r in proxmox_haresource.lb : k => r.resource_id }
}

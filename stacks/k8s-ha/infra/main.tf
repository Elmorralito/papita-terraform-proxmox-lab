data "terraform_remote_state" "papita_lab" {
  count = var.use_fixture ? 0 : (var.use_remote_state ? 1 : 0)

  backend = "s3"
  config = {
    bucket  = var.hub_state_bucket
    key     = var.hub_state_key
    region  = "us-east-2"
    encrypt = true
  }
}

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  fixture = jsondecode(file("${path.module}/spoke_contract.fixture.json"))
  # Hub state is plan-only, so its nodes map can still name a removed hypervisor.
  # Membership and entry node always come from modules/cluster-facts.
  contract = jsondecode(
    var.use_fixture || !var.use_remote_state
    ? jsonencode(local.fixture)
    : jsonencode(data.terraform_remote_state.papita_lab[0].outputs.spoke_contract)
  )
  lab = merge(local.contract, {
    nodes           = module.cluster_facts.nodes
    ha_nodes        = module.cluster_facts.ha.nodes
    placement_nodes = module.cluster_facts.placement_nodes
    entry_node      = module.cluster_facts.entry_node
    ha_disk_storage = module.cluster_facts.ha.shared_disk_storage_id
    last_verified   = module.cluster_facts.meta.last_verified
  })

  # Hub S3 spoke_contract often lags cutovers (hub-lab is Terraformer plan-only).
  # Start from the fixture topology, overlay hub, then re-assert cutover invariants:
  # kube-vip ⇒ empty load_balancers; worker catalog always includes 01–05 definitions.
  k8s_hub = try(local.lab.k8s, {})
  api_lb_mode = coalesce(
    try(local.k8s_hub.api_lb_mode, null),
    local.fixture.k8s.api_lb_mode
  )
  k8s = merge(
    local.fixture.k8s,
    local.k8s_hub,
    {
      api_lb_mode = local.api_lb_mode
      load_balancers = (
        local.api_lb_mode == "kube-vip"
        ? {}
        : try(local.k8s_hub.load_balancers, local.fixture.k8s.load_balancers)
      )
      workers = merge(
        local.fixture.k8s.workers,
        try(local.k8s_hub.workers, {})
      )
      control_planes = merge(
        local.fixture.k8s.control_planes,
        try(local.k8s_hub.control_planes, {})
      )
    }
  )

  ssh_public_key = trimspace(
    var.ssh_public_key != "" ? var.ssh_public_key : try(file(var.ssh_public_key_file), "")
  )

  template_vm_id    = var.template_vm_id != null ? var.template_vm_id : try(local.k8s.template_vm_id, null)
  template_node     = try(local.k8s.template_node, "pve-001")
  snippet_datastore = var.snippet_datastore != null ? var.snippet_datastore : try(local.k8s.snippet_datastore, null)

  # Dual profiles — see docs/K8S-ARCHITECTURE.md.
  # full (default): 1x CP (4c/4G pve-001 local-lvm) + 2x 20 GiB PVE-HA workers (pve-003, pve-004).
  # energy-save: emergency fallback when pve-004 is offline (1x CP + worker-01 only).
  sizing = {
    full = {
      control_planes = {
        k8s-cp-01 = { cpu_cores = 4, memory_mb = 4096 }
      }
      worker_keys = ["k8s-worker-01", "k8s-worker-02"]
      workers = {
        k8s-worker-01 = { cpu_cores = 8, memory_mb = 20480 }
        k8s-worker-02 = { cpu_cores = 6, memory_mb = 20480 }
      }
    }
    energy-save = {
      control_planes = {
        k8s-cp-01 = { cpu_cores = 4, memory_mb = 4096 }
      }
      worker_keys = ["k8s-worker-01"]
      workers = {
        k8s-worker-01 = { cpu_cores = 8, memory_mb = 20480 }
      }
    }
  }

  # HA membership is every cluster node. Worker homes stay on placement_nodes
  # so adding pve-002 to HA does not re-slot live workers. Workers omit entry_node.
  cluster_nodes     = local.lab.ha_nodes
  placement_nodes   = try(local.lab.placement_nodes, local.lab.ha_nodes)
  keeper_free_nodes = [for n in local.placement_nodes : n if n != local.lab.entry_node]
  worker_nodes      = length(local.keeper_free_nodes) > 0 ? local.keeper_free_nodes : local.placement_nodes
  worker_ha_nodes   = [for n in local.cluster_nodes : n if n != local.lab.entry_node]

  workers_catalog = var.workers_override != null ? var.workers_override : local.k8s.workers
  worker_keys     = var.workers_override != null ? sort(keys(var.workers_override)) : local.sizing[var.sizing_profile].worker_keys
  workers_selected = {
    for name in local.worker_keys : name => merge(
      local.workers_catalog[name],
      try(local.sizing[var.sizing_profile].workers[name], {})
    )
    if contains(keys(local.workers_catalog), name)
  }
  workers = {
    for idx, name in sort(keys(local.workers_selected)) : name => merge(
      local.workers_selected[name],
      { pve_node = local.worker_nodes[idx % length(local.worker_nodes)] }
    )
  }
  # Filter against sizing.control_planes so stale S3 hub state cannot re-introduce cp-02/cp-03.
  control_planes_selected = {
    for name in sort(keys(local.sizing[var.sizing_profile].control_planes)) : name => merge(
      local.k8s.control_planes[name],
      local.sizing[var.sizing_profile].control_planes[name]
    )
    if contains(keys(local.k8s.control_planes), name)
  }
  control_planes = {
    for idx, name in sort(keys(local.control_planes_selected)) : name => merge(
      local.control_planes_selected[name],
      {
        pve_node = (
          length(local.control_planes_selected) == 1
          ? local.lab.entry_node
          : local.cluster_nodes[idx % length(local.cluster_nodes)]
        )
      }
    )
  }
  load_balancers = {
    for idx, name in sort(keys(local.k8s.load_balancers)) : name => merge(
      local.k8s.load_balancers[name],
      { pve_node = local.cluster_nodes[idx % length(local.cluster_nodes)] }
    )
  }

  control_plane_backends = [
    for name, cp in local.control_planes : {
      name = name
      ip   = cp.ip
    }
  ]

  lan_prefix = tonumber(split("/", local.lab.network.lan_cidr)[1])
}

module "api_lb" {
  source = "../../../modules/k8s-api-lb"

  manage              = var.manage && false # P5 decommission
  template_vm_id      = local.template_vm_id
  template_node       = local.template_node
  snippet_upload_node = try(local.k8s.template_node, "pve-001")
  snippet_datastore   = local.snippet_datastore
  vm_datastore        = try(local.k8s.vm_datastore, null) != null ? local.k8s.vm_datastore : local.lab.ha_disk_storage
  bridge              = local.lab.default_bridge
  node_gateway        = local.lab.network.lan_gateway
  node_cidr           = local.lan_prefix
  dns_servers         = [local.lab.network.lan_gateway]
  dns_domain          = local.k8s.dns_domain
  ssh_public_key      = local.ssh_public_key
  api_vip             = local.k8s.api_vip
  ha_nodes            = local.cluster_nodes
  control_plane_nodes = local.control_plane_backends
  load_balancers      = local.load_balancers
}

module "control_plane" {
  source = "../../../modules/k8s-control-plane"

  manage               = var.manage && false # P5 decommission
  template_vm_id       = local.template_vm_id
  template_node        = local.template_node
  snippet_upload_node  = try(local.k8s.template_node, "pve-001")
  snippet_datastore    = local.snippet_datastore
  vm_datastore         = var.cp_vm_datastore
  max_relocate         = var.cp_max_relocate
  bridge               = local.lab.default_bridge
  node_gateway         = local.lab.network.lan_gateway
  node_cidr            = local.lan_prefix
  dns_servers          = [local.lab.network.lan_gateway]
  dns_domain           = local.k8s.dns_domain
  ssh_public_key       = local.ssh_public_key
  api_vip              = local.k8s.api_vip
  api_dns_name         = local.k8s.api_dns_name
  api_port             = local.k8s.api_port
  kubernetes_version   = var.kubernetes_version
  kubernetes_apt_minor = var.kubernetes_apt_minor
  ha_nodes             = local.cluster_nodes
  control_planes       = local.control_planes

  depends_on = [module.api_lb]
}

module "workers" {
  source = "../../../modules/k8s-worker-pool"

  manage               = var.manage && false # P5 decommission
  template_vm_id       = local.template_vm_id
  template_node        = local.template_node
  snippet_upload_node  = try(local.k8s.template_node, "pve-001")
  snippet_datastore    = local.snippet_datastore
  vm_datastore         = try(local.k8s.vm_datastore, null) != null ? local.k8s.vm_datastore : local.lab.ha_disk_storage
  bridge               = local.lab.default_bridge
  node_gateway         = local.lab.network.lan_gateway
  node_cidr            = local.lan_prefix
  dns_servers          = [local.lab.network.lan_gateway]
  dns_domain           = local.k8s.dns_domain
  api_vip              = local.k8s.api_vip
  api_dns_name         = local.k8s.api_dns_name
  ssh_public_key       = local.ssh_public_key
  kubernetes_version   = var.kubernetes_version
  kubernetes_apt_minor = var.kubernetes_apt_minor
  max_relocate         = var.worker_max_relocate
  ha_nodes             = local.worker_ha_nodes
  workers              = local.workers

  depends_on = [module.control_plane]
}

output "cluster_name" {
  value = local.lab.cluster_name
}

output "contract_version" {
  value = try(local.lab.contract_version, "1")
}

output "ops_blockers" {
  description = "Must clear before manage=true."
  value       = try(local.k8s.ops_blockers, [])
}

output "kubernetes_api_endpoint" {
  value = module.api_lb.kubernetes_api_endpoint
}

output "kubernetes_control_plane_endpoint" {
  value = module.control_plane.kubernetes_control_plane_endpoint
}

output "planned_api_lb" {
  value = module.api_lb.planned
}

output "planned_control_plane" {
  value = module.control_plane.planned
}

output "planned_workers" {
  value = module.workers.planned
}

output "worker_count" {
  value = module.workers.worker_count
}

output "sizing_profile" {
  description = "Active CPU/RAM profile: full (3-node default: 1x CP + 2x 20 GiB workers) or energy-save (keep-pair fallback)."
  value       = var.sizing_profile
}

output "ingress_vip_reserved" {
  description = "Reserved for MetalLB/ingress — never reuse as API VIP."
  value       = try(local.k8s.ingress_vip, null)
}

locals {
  ansible_user = "k8sadmin"

  inventory_hosts = merge(
    {
      for name, lb in local.load_balancers : name => {
        ansible_host = lb.ip
        ansible_user = local.ansible_user
        role         = "api-lb"
        vmid         = lb.vm_id
        pve_node     = lb.pve_node
      }
    },
    {
      for name, cp in local.control_planes : name => {
        ansible_host      = cp.ip
        ansible_user      = local.ansible_user
        role              = "control-plane"
        vmid              = cp.vm_id
        pve_node          = cp.pve_node
        bootstrap_primary = name == "k8s-cp-01"
        kubeadm_config    = "/etc/kubernetes/kubeadm-cluster.yaml"
      }
    },
    {
      for name, w in local.workers : name => {
        ansible_host = w.ip
        ansible_user = local.ansible_user
        role         = "worker"
        vmid         = w.vm_id
        pve_node     = w.pve_node
      }
    },
  )

  # Structured inventory for Ansible / bootstrap scripts (stable keys).
  ansible_inventory = {
    all = {
      vars = {
        ansible_user                      = local.ansible_user
        ansible_python_interpreter        = "/usr/bin/python3"
        cluster_name                      = local.lab.cluster_name
        kubernetes_api_vip                = local.k8s.api_vip
        kubernetes_api_dns                = local.k8s.api_dns_name
        kubernetes_api_port               = local.k8s.api_port
        kubernetes_api_endpoint           = module.api_lb.kubernetes_api_endpoint
        kubernetes_control_plane_endpoint = module.control_plane.kubernetes_control_plane_endpoint
        kubernetes_ingress_vip            = try(local.k8s.ingress_vip, null)
        proxmox_template_vm_id            = try(local.k8s.template_vm_id, null)
        proxmox_snippet_datastore         = try(local.k8s.snippet_datastore, null)
        proxmox_vm_datastore              = try(local.k8s.vm_datastore, local.lab.ha_disk_storage)
        kubeadm_config_path               = "/etc/kubernetes/kubeadm-cluster.yaml"
      }
      children = {
        k8s_api_lb = {
          hosts = {
            for name, lb in local.load_balancers : name => {
              ansible_host = lb.ip
              vmid         = lb.vm_id
              pve_node     = lb.pve_node
            }
          }
        }
        k8s_control_plane = {
          hosts = {
            for name, cp in local.control_planes : name => {
              ansible_host      = cp.ip
              vmid              = cp.vm_id
              pve_node          = cp.pve_node
              bootstrap_primary = name == "k8s-cp-01"
            }
          }
        }
        k8s_workers = {
          hosts = {
            for name, w in local.workers : name => {
              ansible_host = w.ip
              vmid         = w.vm_id
              pve_node     = w.pve_node
            }
          }
        }
      }
    }
  }
}

output "inventory_hosts" {
  description = "Flat host map (name → ansible_host / role / vmid / pve_node) for scripts."
  value       = local.inventory_hosts
}

output "ansible_inventory" {
  description = "Ansible-oriented inventory object (groups k8s_api_lb, k8s_control_plane, k8s_workers)."
  value       = local.ansible_inventory
}

output "bootstrap" {
  description = "Hints for the out-of-band kubeadm bootstrap stage."
  value = {
    primary_control_plane = "k8s-cp-01"
    primary_host          = local.k8s.control_planes["k8s-cp-01"].ip
    api_vip               = local.k8s.api_vip
    api_dns               = local.k8s.api_dns_name
    api_endpoint          = module.control_plane.kubernetes_control_plane_endpoint
    kubeadm_init          = "sudo kubeadm init --config /etc/kubernetes/kubeadm-cluster.yaml --upload-certs"
    runbook               = "docs/K8S-BOOTSTRAP.md"
  }
}

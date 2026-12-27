/**
 * Pure facts for cluster pvecm-oldtimers.
 * Encodes papita-proxmox-lab/docs/ARCHITECTURE.md — no Proxmox resources.
 * Does not create, import, or manage guests (no recreate risk).
 */

locals {
  cluster_name = "pvecm-oldtimers"
  entry_node   = "pve-001"

  network = {
    lan_cidr       = "172.16.0.0/16"
    lan_gateway    = "172.16.0.1"
    wan_cidr       = "192.168.78.0/24"
    tailscale_cidr = "100.64.0.0/10"
    bridges = {
      lan = {
        name = "vmbr0"
        role = "cluster_lan_management_corosync"
      }
      wan = {
        name = "vmbr1"
        role = "upstream_toward_isp"
      }
    }
  }

  nodes = {
    "pve-001" = {
      ring0_addr = "172.16.0.101"
      role       = "entry"
    }
    # Rejoined 2026-12-16 and stays as the 4th node (owner decision 2026-12-18).
    # Address follows the .10N convention; confirm with `pvecm status` (read-only).
    # Full HA member. Guest placement stays on the prior ring until a later move.
    "pve-002" = {
      ring0_addr = "172.16.0.102"
      role       = "member"
    }
    "pve-003" = {
      ring0_addr = "172.16.0.103"
      role       = "member"
    }
    "pve-004" = {
      ring0_addr = "172.16.0.104"
      role       = "member"
    }
    # Joined 2026-12-23. Full HA member. Guest placement stays on the prior ring
    # so live K8s workers do not re-slot.
    "pve-005" = {
      ring0_addr = "172.16.0.105"
      role       = "member"
    }
  }

  qdevice = {
    host    = "172.16.0.99"
    service = "corosync-qnetd"
    note    = "Not TrueNAS; external quorum only."
  }

  truenas = {
    host      = "172.16.0.236"
    pool_main = "main_data_storage"
    # Overlay: papita-proxmox-lab/deploy/setup/misc/cluster/default.truenas.nfs.env
    nfs_exports = {
      main = {
        export_path      = "/mnt/main_data_storage"
        pve_storage_id   = "truenas-nfs-main"
        content          = "images,rootdir"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = true
      }
      media = {
        # Live PVE media storage mounts this USB dataset.
        export_path    = "/mnt/usb_snapshots/ct-templates"
        pve_storage_id = "truenas-nfs-media"
        # vztmpl also receives OCI registry pulls (PVE 9.1+ / proxmox_oci_image).
        content          = "vztmpl,import,snippets"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = false
      }
      iso = {
        # Live PVE ISO storage mounts this USB dataset.
        export_path      = "/mnt/usb_snapshots/iso"
        pve_storage_id   = "truenas-nfs-iso"
        content          = "iso"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = false
      }
      oci = {
        # USB OCI dataset. PVE does not mount a separate OCI storage ID;
        # OCI pulls stay on truenas-nfs-media.
        export_path      = "/mnt/usb_snapshots/oci-images"
        pve_storage_id   = "truenas-nfs-oci"
        content          = "vztmpl,import"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = false
      }
      logs = {
        export_path      = "/mnt/main_data_storage/logs"
        pve_storage_id   = "truenas-nfs-logs"
        content          = "backup"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = false
      }
      pve = {
        # Created on TrueNAS apply; PVE storage is added after that apply.
        export_path      = "/mnt/main_data_storage/pve"
        pve_storage_id   = "truenas-nfs-pve"
        content          = "images,rootdir"
        mount_options    = "vers=4.1,hard,nconnect=4"
        ha_capable_disks = true
      }
    }
    # All five cluster members (pve-005 joined 2026-12-23).
    nfs_client_hosts_documented = [
      "172.16.0.101",
      "172.16.0.102",
      "172.16.0.103",
      "172.16.0.104",
      "172.16.0.105",
    ]
    nfs_client_hosts_missing = []
    # K8s workers mount k8s-csi through the pool root export until that dataset
    # has its own share. Keep these IPs on the root share only.
    nfs_direct_hosts = [
      "172.16.30.31",
      "172.16.30.32",
    ]
  }

  storage_local = {
    "local-lvm" = {
      type    = "lvmthin"
      content = "images,rootdir"
      shared  = false
    }
    "local" = {
      type    = "dir"
      path    = "/var/lib/vz"
      content = "iso,vztmpl,import,backup"
      shared  = false
    }
  }

  # All cluster members are HA members. Sorted names are affinity priority
  # (first = highest): pve-001, pve-002, pve-003, pve-004, pve-005.
  ha_member_nodes = sort(keys(local.nodes))

  # Guest placement ring stays on the nodes that already host live guests.
  # Inserting pve-002 into this ring would re-slot k8s-worker-01/02.
  placement_nodes = ["pve-001", "pve-003", "pve-004"]

  ha = {
    group_name             = "papita-ha"
    nodes                  = local.ha_member_nodes
    auto_enroll_nfs_guests = false
    shared_disk_storage_id = "truenas-nfs-pve"
  }

  # Inventory only — not Terraform-managed in MVP (no import / no recreate).
  unmanaged_guests = {
    "232" = {
      name                = "papita-lab-runner"
      type                = "lxc"
      node                = "pve-001"
      ip                  = "172.16.20.12"
      storage             = "truenas-nfs-pve"
      ha_eligible         = false
      role                = "ci_runner"
      manage_in_terraform = false
    }
  }

  # Suggested bands for spoke projects (convention, not enforced).
  vmid_bands = {
    infra = { min = 100, max = 199 }
    apps  = { min = 200, max = 899 }
    temp  = { min = 900, max = 999 }
  }

  # Placement: CP pinned to entry_node (local-lvm); workers spread across keeper-free nodes.
  worker_placement_nodes = (
    length([for n in local.placement_nodes : n if n != local.entry_node]) > 0
    ? [for n in local.placement_nodes : n if n != local.entry_node]
    : local.placement_nodes
  )
  k8s_load_balancer_specs = {}
  k8s_control_plane_specs = {
    k8s-cp-01 = { vm_id = 242, ip = "172.16.30.21", cpu_cores = 4, memory_mb = 4096, pve_node = local.entry_node }
  }
  k8s_worker_specs = {
    k8s-worker-01 = { vm_id = 245, ip = "172.16.30.31", cpu_cores = 8, memory_mb = 20480 }
    k8s-worker-02 = { vm_id = 246, ip = "172.16.30.32", cpu_cores = 6, memory_mb = 20480 }
  }
  k8s_load_balancers = {
    for idx, name in sort(keys(local.k8s_load_balancer_specs)) : name => merge(
      local.k8s_load_balancer_specs[name],
      { pve_node = local.placement_nodes[idx % length(local.placement_nodes)] }
    )
  }
  k8s_control_planes = {
    for idx, name in sort(keys(local.k8s_control_plane_specs)) : name => merge(
      local.k8s_control_plane_specs[name],
      { pve_node = coalesce(try(local.k8s_control_plane_specs[name].pve_node, null), local.placement_nodes[idx % length(local.placement_nodes)]) }
    )
  }
  k8s_workers = {
    for idx, name in sort(keys(local.k8s_worker_specs)) : name => merge(
      local.k8s_worker_specs[name],
      { pve_node = local.worker_placement_nodes[idx % length(local.worker_placement_nodes)] }
    )
  }

  # Planned Kubernetes HA topology for stacks/k8s-ha.
  # IPs use 172.16.30.0/24 inside lan_cidr; VMIDs use apps band (avoid 100/101/230/231/232).
  # Ops verified 2026-12-04: snippets on truenas-nfs-media, template 9000, CP local-lvm on pve-001.
  k8s = {
    api_vip           = "172.16.30.10"
    api_dns_name      = "api.k8s.oldtimers.lab"
    api_port          = 6443
    dns_domain        = "k8s.oldtimers.lab"
    ingress_vip       = "172.16.30.50" # application ingress only — never the API VIP
    vm_datastore      = "truenas-nfs-main"
    cp_vm_datastore   = "local-lvm"
    cp_max_relocate   = 0
    snippet_datastore = "truenas-nfs-media"
    template_vm_id    = 9000 # debian-13-genericcloud (cloud-init + guest-agent; not Ubuntu)
    template_node     = local.entry_node
    # Capacity model: docs/K8S-ARCHITECTURE.md — kube-vip API VIP; 1x CP (local-lvm) + PVE-HA workers.
    api_lb_mode    = "kube-vip"
    load_balancers = local.k8s_load_balancers
    control_planes = local.k8s_control_planes
    workers        = local.k8s_workers
    ops_blockers   = []
  }

  # Compose CT-HATCHET (P1c). Hostnum follows CT-EDGE-B. Engine cutover stays a later window.
  compose_hatchet = {
    hostname = "hatchet"
    vmid     = 262
    hostnum  = 62
    prefix   = split("/", local.network.lan_cidr)[1]
    ipv4     = cidrhost(local.network.lan_cidr, 20 * 256 + 62)
  }

  # Compose edge-gw (P1b). Guest hostnums match stacks/edge-gw; VIP is LAN-only until the relay window.
  compose_edge = {
    vip_hostnum = 59
    vip         = cidrhost(local.network.lan_cidr, 20 * 256 + 59)
    prefix      = split("/", local.network.lan_cidr)[1]
    # Envoy public gateway LAN VIP. Not ingress-nginx. Never WAN-forward.
    k8s_public_gateway_vip = cidrhost(local.network.lan_cidr, 20 * 256 + 51)
    guests = {
      for name, spec in {
        edge-a = { hostname = "edge-a", vmid = 260, hostnum = 60, priority = 150 }
        edge-b = { hostname = "edge-b", vmid = 261, hostnum = 61, priority = 100 }
        } : name => merge(spec, {
          ipv4 = cidrhost(local.network.lan_cidr, 20 * 256 + spec.hostnum)
      })
    }
  }

  meta = {
    architecture_source = var.architecture_source
    last_verified       = var.last_verified
    live_reconciled     = var.live_reconciled
    ops_repo            = "papita-proxmox-lab"
    boundary            = "Ops owns bootstrap/HA/QDevice/NFS attach; this module owns declarative facts for spokes."
  }
}

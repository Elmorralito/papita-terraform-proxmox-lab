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
  }

  qdevice = {
    host    = "172.16.0.99"
    service = "corosync-qnetd"
    note    = "Not TrueNAS; external quorum only."
  }

  truenas = {
    host      = "172.16.0.100"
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
        export_path    = "/mnt/main_data_storage/ct-templates"
        pve_storage_id = "truenas-nfs-media"
        # vztmpl also receives OCI registry pulls (PVE 9.1+ / proxmox_oci_image).
        content          = "iso,vztmpl,import"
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
    }
    # ARCHITECTURE §6.2 / §8.3: all four PVE LAN IPs write-verified on NFS (2026-09-23).
    nfs_client_hosts_documented = [
      "172.16.0.101",
      "172.16.0.102",
      "172.16.0.103",
      "172.16.0.104",
    ]
    nfs_client_hosts_missing = []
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

  ha = {
    group_name             = "papita-ha"
    nodes                  = ["pve-001", "pve-003", "pve-002", "pve-004"]
    auto_enroll_nfs_guests = false
    shared_disk_storage_id = "truenas-nfs-main"
  }

  # Inventory only — not Terraform-managed in MVP (no import / no recreate).
  unmanaged_guests = {
    "100" = {
      name                = "pfSense-FW001"
      node                = "pve-001"
      storage             = "local-lvm"
      ha_eligible         = false
      role                = "edge_firewall"
      manage_in_terraform = false
    }
    "101" = {
      name                = "Fedora-Testing"
      node                = "pve-001"
      storage             = "local-lvm"
      ha_eligible         = false
      role                = "test"
      manage_in_terraform = false
    }
  }

  # Suggested bands for spoke projects (convention, not enforced).
  vmid_bands = {
    infra = { min = 100, max = 199 }
    apps  = { min = 200, max = 899 }
    temp  = { min = 900, max = 999 }
  }

  # Planned Kubernetes HA topology for stacks/k8s-ha.
  # IPs use 172.16.30.0/24 inside lan_cidr; VMIDs use apps band (avoid 100/101/230).
  # Ops verified 2026-09-23: snippets on truenas-nfs-media, template 9000, NFS writable on pve-003.
  k8s = {
    api_vip           = "172.16.30.10"
    api_dns_name      = "api.k8s.oldtimers.lab"
    api_port          = 6443
    dns_domain        = "k8s.oldtimers.lab"
    ingress_vip       = "172.16.30.50" # application ingress only — never the API VIP
    vm_datastore      = "truenas-nfs-main"
    snippet_datastore = "truenas-nfs-media"
    template_vm_id    = 9000 # debian-13-genericcloud (cloud-init + guest-agent; not Ubuntu)
    template_node     = "pve-001"
    # Capacity model: docs/K8S-ARCHITECTURE.md — kube-vip API VIP; no LB VMs 240/241.
    # Keep-pair energy-save: pve-001 + pve-003. Full: 5× medium workers across all nodes.
    api_lb_mode    = "kube-vip"
    load_balancers = {}
    control_planes = {
      k8s-cp-01 = { pve_node = "pve-003", vm_id = 242, ip = "172.16.30.21", cpu_cores = 4, memory_mb = 8192 }
      k8s-cp-02 = { pve_node = "pve-001", vm_id = 243, ip = "172.16.30.22", cpu_cores = 4, memory_mb = 8192 }
      k8s-cp-03 = { pve_node = "pve-004", vm_id = 244, ip = "172.16.30.23", cpu_cores = 4, memory_mb = 8192 }
    }
    workers = {
      k8s-worker-01 = { pve_node = "pve-003", vm_id = 245, ip = "172.16.30.31", cpu_cores = 6, memory_mb = 12288 }
      k8s-worker-02 = { pve_node = "pve-001", vm_id = 246, ip = "172.16.30.32", cpu_cores = 6, memory_mb = 12288 }
      k8s-worker-03 = { pve_node = "pve-002", vm_id = 247, ip = "172.16.30.33", cpu_cores = 6, memory_mb = 12288 }
      k8s-worker-04 = { pve_node = "pve-004", vm_id = 248, ip = "172.16.30.34", cpu_cores = 6, memory_mb = 12288 }
      k8s-worker-05 = { pve_node = "pve-003", vm_id = 249, ip = "172.16.30.35", cpu_cores = 6, memory_mb = 12288 }
    }
    ops_blockers = []
  }

  meta = {
    architecture_source = var.architecture_source
    last_verified       = var.last_verified
    live_reconciled     = var.live_reconciled
    ops_repo            = "papita-proxmox-lab"
    boundary            = "Ops owns bootstrap/HA/QDevice/NFS attach; this module owns declarative facts for spokes."
  }
}

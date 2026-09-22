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
    # ARCHITECTURE §6.2 / §8.3: .103 omitted from NFS host ACL (open follow-up).
    nfs_client_hosts_documented = [
      "172.16.0.101",
      "172.16.0.102",
      "172.16.0.104",
    ]
    nfs_client_hosts_missing = [
      "172.16.0.103", # pve-003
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

  meta = {
    architecture_source = var.architecture_source
    last_verified       = var.last_verified
    live_reconciled     = var.live_reconciled
    ops_repo            = "papita-proxmox-lab"
    boundary            = "Ops owns bootstrap/HA/QDevice/NFS attach; this module owns declarative facts for spokes."
  }
}

# Adoption of live TrueNAS objects, applied through GitHub Atlantis. Pools stay
# data sources so this stack cannot recreate or destroy them. Apps, disks,
# periodic snapshot tasks, and PVE NFS storage IDs stay out of this stack.
#
# Live inventory 2026-12-22 after destroy/recreate:
#   main_data_storage: internal 1.8 TiB mirror (HA NFS + k8s-csi)
#   usb_snapshots: USB 3.6 TiB mirror
#   source child datasets still on main: ct-templates (ISO + CT + snippets),
#     logs, oci-images, k8s-csi
#   destination datasets on usb_snapshots: iso, ct-templates, oci-images, logs
#   NFS shares 5-8, scrub tasks 1, 3, 4
# Apply only after a human reviews the Atlantis PR plan and comments apply.
# Dataset import uses provider 1.6.2: 1.11 guid lookup fails on TrueNAS 25.04.
# Re-import is required after the 2026-12-22 recreate: share and scrub IDs changed.
# NFS paths stay on the source datasets until a reviewed cutover: PVE still
# mounts those exports, and the ISO/CT split needs a directory copy.

locals {
  child_datasets = {
    ct_templates = "main_data_storage/ct-templates"
    logs         = "main_data_storage/logs"
    oci_images   = "main_data_storage/oci-images"
    k8s_csi      = "main_data_storage/k8s-csi"
  }

  usb_datasets = {
    iso          = "usb_snapshots/iso"
    ct_templates = "usb_snapshots/ct-templates"
    oci_images   = "usb_snapshots/oci-images"
    logs         = "usb_snapshots/logs"
  }

  usb_replicas = {
    ct_templates = {
      source = "ct_templates"
      target = "ct_templates"
    }
    oci_images = {
      source = "oci_images"
      target = "oci_images"
    }
    logs = {
      source = "logs"
      target = "logs"
    }
  }

  nfs_shares = {
    main = {
      import_id = "5"
      dataset   = "main"
      comment   = "papita lab PVE NFS (restored)"
    }
    media = {
      import_id = "6"
      dataset   = "ct_templates"
      comment   = "papita lab PVE NFS (restored)"
    }
    oci = {
      import_id = "7"
      dataset   = "oci_images"
      comment   = "papita lab PVE NFS (restored)"
    }
    logs = {
      import_id = "8"
      dataset   = "logs"
      comment   = "papita lab PVE NFS (restored)"
    }
  }

  scrub_tasks = {
    core = {
      import_id = "1"
      pool      = "core"
    }
    main = {
      import_id = "3"
      pool      = "main"
    }
    usb = {
      import_id = "4"
      pool      = "usb"
    }
  }
}

data "truenas_pool" "core" {
  count = var.adopt ? 1 : 0
  name  = "core-components"
}

data "truenas_pool" "main" {
  count = var.adopt ? 1 : 0
  name  = "main_data_storage"
}

data "truenas_pool" "usb" {
  count = var.adopt ? 1 : 0
  name  = "usb_snapshots"
}

data "truenas_dataset" "main_root" {
  count = var.adopt ? 1 : 0
  name  = "main_data_storage"
}

locals {
  pool_ids = var.adopt ? {
    core = data.truenas_pool.core[0].id
    main = data.truenas_pool.main[0].id
    usb  = data.truenas_pool.usb[0].id
  } : {}
}

resource "truenas_dataset" "child" {
  for_each = var.adopt ? local.child_datasets : {}
  name     = each.value

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "usb_child" {
  for_each = var.adopt ? local.usb_datasets : {}
  name     = each.value

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_replication_task" "usb" {
  for_each = var.adopt ? local.usb_replicas : {}

  name               = "usb-${replace(each.key, "_", "-")}"
  direction          = "PUSH"
  transport          = "LOCAL"
  source_datasets    = [truenas_dataset.child[each.value.source].name]
  target_dataset     = truenas_dataset.usb_child[each.value.target].name
  recursive          = false
  auto               = false
  enabled            = true
  allow_from_scratch = true
  retention_policy   = "NONE"
  readonly           = "SET"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "share" {
  for_each = var.adopt ? local.nfs_shares : {}

  path = (
    each.value.dataset == "main"
    ? data.truenas_dataset.main_root[0].mountpoint
    : truenas_dataset.child[each.value.dataset].mountpoint
  )
  comment       = each.value.comment
  enabled       = true
  ro            = false
  networks      = var.nfs_networks
  maproot_user  = "root"
  maproot_group = "root"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_scrub_task" "pool" {
  for_each = var.adopt ? local.scrub_tasks : {}

  pool      = local.pool_ids[each.value.pool]
  threshold = 35
  enabled   = true

  schedule = {
    minute = "00"
    hour   = "00"
    dom    = "*"
    month  = "*"
    dow    = "7"
  }

  lifecycle {
    prevent_destroy = true
  }
}

import {
  for_each = var.adopt ? local.child_datasets : {}
  to       = truenas_dataset.child[each.key]
  id       = each.value
}

import {
  for_each = var.adopt ? local.nfs_shares : {}
  to       = truenas_nfs_share.share[each.key]
  id       = each.value.import_id
}

import {
  for_each = var.adopt ? local.scrub_tasks : {}
  to       = truenas_scrub_task.pool[each.key]
  id       = each.value.import_id
}

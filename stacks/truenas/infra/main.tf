# Plan-only adoption of live TrueNAS objects. Pools stay data sources so this
# stack cannot recreate or destroy them. Apps, disks, snapshot tasks, and PVE
# NFS storage IDs stay out of this stack.
#
# Live inventory 2026-12-21:
#   child datasets: ct-templates, logs, oci-images, k8s-csi
#   NFS shares 1-4, scrub tasks 1-2
# First apply is forbidden until a human reviews a live plan and says yes.
# Dataset import uses provider 1.6.2: 1.11 guid lookup fails on TrueNAS 25.04.

locals {
  child_datasets = {
    ct_templates = "main_data_storage/ct-templates"
    logs         = "main_data_storage/logs"
    oci_images   = "main_data_storage/oci-images"
    k8s_csi      = "main_data_storage/k8s-csi"
  }

  nfs_shares = {
    main = {
      import_id = "1"
      dataset   = "main"
      comment   = "papita lab PVE NFS (restored)"
    }
    media = {
      import_id = "2"
      dataset   = "ct_templates"
      comment   = "papita lab PVE NFS (restored)"
    }
    oci = {
      import_id = "3"
      dataset   = "oci_images"
      comment   = "papita lab PVE NFS (restored)"
    }
    logs = {
      import_id = "4"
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
      import_id = "2"
      pool      = "main"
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

data "truenas_dataset" "main_root" {
  count = var.adopt ? 1 : 0
  name  = "main_data_storage"
}

resource "truenas_dataset" "child" {
  for_each = var.adopt ? local.child_datasets : {}
  name     = each.value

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

  pool      = each.value.pool == "core" ? data.truenas_pool.core[0].id : data.truenas_pool.main[0].id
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

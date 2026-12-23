# Adoption of live TrueNAS objects, applied through GitHub Terraformer. Pools stay
# data sources so this stack cannot recreate or destroy them. Apps, disks,
# and PVE NFS storage IDs stay out of this stack. Every NAS dataset, NFS
# share, replica, ISO split job, scrub, and periodic snapshot task this lab
# uses is declared here.
#
# Live inventory 2026-12-23 after the USB landing work:
#   main_data_storage: internal 1.8 TiB mirror (HA NFS + k8s-csi + logs)
#   usb_snapshots: USB 3.6 TiB mirror
#   live USB datasets: iso, ct-templates, oci-images
#     no periodic snapshots on those three
#   snapshot replica datasets: usb_snapshots/core-components,
#     usb_snapshots/main_data_storage,
#     usb_snapshots/main_data_storage/logs
#   child datasets kept on main: logs, k8s-csi, pve
#   retired main media datasets: ct-templates, oci-images
#   NFS shares 5 and 8 still export the main_data_storage paths
#   NFS shares 9-11 export the USB CT, OCI, and ISO datasets
#   k8s-csi is not replicated; Kubernetes is being decommissioned
# Apply only after a human reviews the Terraformer PR plan and comments apply.
# Shares 6-7 are deleted. The old main CT and OCI datasets remain because the
# provider refuses to delete non-empty datasets. This change moves the
# unindexed retired dataset addresses onto the counted resources and records
# force_destroy. A later change removes those datasets.
# Dataset import uses provider 1.6.2: 1.11 guid lookup fails on TrueNAS 25.04.
# Re-import is required after the 2026-12-22 recreate: share and scrub IDs changed.
# PVE media and ISO now mount the USB export paths. This stack retires the
# old main_data_storage/ct-templates and main_data_storage/oci-images datasets
# and their NFS shares 6-7. Share 8 keeps exporting logs from
# main_data_storage/logs.
# This stack also creates main_data_storage/pve (64K) and exports it. Guest disk
# moves onto that dataset, the new PVE storage ID, and retirement of the root
# export stay outside this stack. NFS ACLs allow PVE node hosts; the root share
# also allows the K8s workers that mount k8s-csi through that export.

locals {
  child_datasets = {
    logs    = "main_data_storage/logs"
    k8s_csi = "main_data_storage/k8s-csi"
  }

  usb_datasets = {
    iso               = "usb_snapshots/iso"
    ct_templates      = "usb_snapshots/ct-templates"
    oci_images        = "usb_snapshots/oci-images"
    core_components   = "usb_snapshots/core-components"
    main_data_storage = "usb_snapshots/main_data_storage"
    logs              = "usb_snapshots/main_data_storage/logs"
  }

  usb_replicas = {
    core_components = {
      name           = "usb-core-components"
      source_key     = "core"
      target         = "core_components"
      recursive      = true
      snapshot_tasks = [1]
    }
    main_data_storage = {
      name           = "usb-main-data-storage"
      source_key     = "main"
      target         = "main_data_storage"
      recursive      = false
      snapshot_tasks = [11, 13, 15]
    }
    logs = {
      name           = "usb-logs"
      source_key     = "logs"
      target         = "logs"
      recursive      = false
      snapshot_tasks = [14, 16]
    }
  }

  usb_nfs_shares = {
    media = {
      import_id = "9"
      dataset   = "ct_templates"
      comment   = "papita lab PVE NFS CT templates USB"
    }
    oci = {
      import_id = "10"
      dataset   = "oci_images"
      comment   = "papita lab PVE NFS OCI images USB"
    }
    iso = {
      import_id = "11"
      dataset   = "iso"
      comment   = "papita lab PVE NFS ISO store USB"
    }
  }

  nfs_shares = {
    main = {
      import_id = "5"
      dataset   = "main"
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

  snapshot_8hourly = {
    lifetime_unit  = "HOUR"
    lifetime_value = 48
    naming_schema  = "auto-8hourly-%Y-%m-%d_%H-%M"
    minute         = "0"
    hour           = "*/8"
    dow            = "*"
    allow_empty    = true
  }
  snapshot_daily_0115 = {
    lifetime_unit  = "DAY"
    lifetime_value = 14
    naming_schema  = "auto-daily-%Y-%m-%d_%H-%M"
    minute         = "15"
    hour           = "1"
    dow            = "*"
    allow_empty    = true
  }
  snapshot_weekly_0115 = {
    lifetime_unit  = "WEEK"
    lifetime_value = 8
    naming_schema  = "auto-weekly-%Y-%m-%d_%H-%M"
    minute         = "15"
    hour           = "1"
    dow            = "sun"
    allow_empty    = true
  }
  snapshot_weekly_1w = {
    lifetime_unit  = "WEEK"
    lifetime_value = 1
    naming_schema  = "auto-core-components-%Y-%m-%d_%H-%M"
    minute         = "0"
    hour           = "0"
    dow            = "sun"
    allow_empty    = false
  }
  snapshot_tasks = {
    core_weekly  = merge(local.snapshot_weekly_1w, { dataset = "core", recursive = true, import_id = "1" })
    main_8hourly = merge(local.snapshot_8hourly, { dataset = "main", recursive = false, import_id = "11" })
    main_daily   = merge(local.snapshot_daily_0115, { dataset = "main", recursive = false, import_id = "13" })
    main_weekly  = merge(local.snapshot_weekly_0115, { dataset = "main", recursive = false, import_id = "15" })
    logs_daily   = merge(local.snapshot_daily_0115, { dataset = "logs", recursive = false, import_id = "14" })
    logs_weekly  = merge(local.snapshot_weekly_0115, { dataset = "logs", recursive = false, import_id = "16" })
    pve_8hourly  = merge(local.snapshot_8hourly, { dataset = "pve", recursive = false, import_id = null })
    pve_daily    = merge(local.snapshot_daily_0115, { dataset = "pve", recursive = false, import_id = null })
    pve_weekly   = merge(local.snapshot_weekly_0115, { dataset = "pve", recursive = false, import_id = null })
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

data "truenas_dataset" "core_root" {
  count = var.adopt ? 1 : 0
  name  = "core-components"
}

data "truenas_dataset" "main_root" {
  count = var.adopt ? 1 : 0
  name  = "main_data_storage"
}

locals {
  snapshot_datasets = var.adopt ? {
    core = data.truenas_dataset.core_root[0].name
    main = data.truenas_dataset.main_root[0].name
    logs = truenas_dataset.child["logs"].name
    pve  = truenas_dataset.pve[0].name
  } : {}

  replica_sources = var.adopt ? {
    core = data.truenas_dataset.core_root[0].name
    main = data.truenas_dataset.main_root[0].name
    logs = truenas_dataset.child["logs"].name
  } : {}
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

# Retire the old main media datasets and shares 6-7 after PVE moved onto USB.
# Moving them out of the protected resources lets this plan destroy only these.
moved {
  from = truenas_nfs_share.share["media"]
  to   = truenas_nfs_share.retired_main_media
}

removed {
  from = truenas_nfs_share.retired_main_media
  lifecycle {
    destroy = true
  }
}

moved {
  from = truenas_nfs_share.share["oci"]
  to   = truenas_nfs_share.retired_main_oci
}

removed {
  from = truenas_nfs_share.retired_main_oci
  lifecycle {
    destroy = true
  }
}

moved {
  from = truenas_dataset.retired_main_ct_templates
  to   = truenas_dataset.retired_main_ct_templates[0]
}

# The provider refuses to delete a non-empty dataset unless force_destroy is
# already in state. Apply this flag first; a later change removes the resource.
resource "truenas_dataset" "retired_main_ct_templates" {
  count = var.adopt ? 1 : 0

  name          = "main_data_storage/ct-templates"
  force_destroy = true
}

moved {
  from = truenas_dataset.retired_main_oci_images
  to   = truenas_dataset.retired_main_oci_images[0]
}

resource "truenas_dataset" "retired_main_oci_images" {
  count = var.adopt ? 1 : 0

  name          = "main_data_storage/oci-images"
  force_destroy = true
}

resource "truenas_dataset" "usb_child" {
  for_each = var.adopt ? local.usb_datasets : {}
  name     = each.value

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_dataset" "pve" {
  count = var.adopt ? 1 : 0

  name        = "main_data_storage/pve"
  recordsize  = "64K"
  compression = "lz4"
  atime       = "OFF"
  sync        = "STANDARD"
  share_type  = "NFS"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_replication_task" "usb" {
  for_each = var.adopt ? local.usb_replicas : {}

  name                    = each.value.name
  direction               = "PUSH"
  transport               = "LOCAL"
  source_datasets         = [local.replica_sources[each.value.source_key]]
  target_dataset          = truenas_dataset.usb_child[each.value.target].name
  recursive               = each.value.recursive
  auto                    = true
  enabled                 = true
  allow_from_scratch      = true
  retention_policy        = "SOURCE"
  readonly                = "IGNORE"
  periodic_snapshot_tasks = each.value.snapshot_tasks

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
  comment  = each.value.comment
  enabled  = true
  ro       = false
  networks = []
  hosts = (
    each.key == "main"
    ? concat(var.nfs_hosts, var.nfs_direct_hosts)
    : var.nfs_hosts
  )
  maproot_user  = "root"
  maproot_group = "root"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "usb" {
  for_each = var.adopt ? local.usb_nfs_shares : {}

  path          = truenas_dataset.usb_child[each.value.dataset].mountpoint
  comment       = each.value.comment
  enabled       = true
  ro            = false
  networks      = []
  hosts         = var.nfs_hosts
  maproot_user  = "root"
  maproot_group = "root"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_nfs_share" "pve" {
  count = var.adopt ? 1 : 0

  path          = truenas_dataset.pve[0].mountpoint
  comment       = "papita lab PVE NFS guest disks"
  enabled       = true
  ro            = false
  networks      = []
  hosts         = var.nfs_hosts
  maproot_user  = "root"
  maproot_group = "root"

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_cronjob" "iso_split" {
  count = var.adopt ? 1 : 0

  description = "Copy ISO files from USB CT templates onto usb_snapshots/iso"
  command = join(" ", [
    "mkdir -p ${truenas_dataset.usb_child["iso"].mountpoint}/template/iso",
    "&& rsync -a --ignore-existing",
    "${truenas_dataset.usb_child["ct_templates"].mountpoint}/template/iso/",
    "${truenas_dataset.usb_child["iso"].mountpoint}/template/iso/",
  ])
  user    = "root"
  enabled = true
  stdout  = true
  stderr  = false

  schedule = {
    minute = "*/15"
    hour   = "*"
    dom    = "*"
    month  = "*"
    dow    = "*"
  }

  lifecycle {
    prevent_destroy = true
  }
}

resource "truenas_periodic_snapshot_task" "task" {
  for_each = var.adopt ? local.snapshot_tasks : {}

  dataset        = local.snapshot_datasets[each.value.dataset]
  lifetime_unit  = each.value.lifetime_unit
  lifetime_value = each.value.lifetime_value
  naming_schema  = each.value.naming_schema
  recursive      = each.value.recursive
  enabled        = true
  allow_empty    = each.value.allow_empty

  schedule = {
    minute = each.value.minute
    hour   = each.value.hour
    dom    = "*"
    month  = "*"
    dow    = each.value.dow
  }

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
  for_each = var.adopt ? local.usb_datasets : {}
  to       = truenas_dataset.usb_child[each.key]
  id       = each.value
}

import {
  for_each = var.adopt ? local.nfs_shares : {}
  to       = truenas_nfs_share.share[each.key]
  id       = each.value.import_id
}

import {
  for_each = var.adopt ? local.usb_nfs_shares : {}
  to       = truenas_nfs_share.usb[each.key]
  id       = each.value.import_id
}

import {
  for_each = var.adopt ? local.scrub_tasks : {}
  to       = truenas_scrub_task.pool[each.key]
  id       = each.value.import_id
}

import {
  for_each = var.adopt ? {
    core_components   = "3"
    main_data_storage = "4"
    logs              = "5"
  } : {}
  to = truenas_replication_task.usb[each.key]
  id = each.value
}

import {
  for_each = var.adopt ? {
    for k, task in local.snapshot_tasks : k => task.import_id if task.import_id != null
  } : {}
  to = truenas_periodic_snapshot_task.task[each.key]
  id = each.value
}

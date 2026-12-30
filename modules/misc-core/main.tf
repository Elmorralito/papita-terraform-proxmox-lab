/**
 * misc-core — lab "core" misc services.
 * Default asset: HA PostgreSQL OCI application container on LAN
 * (official docker.io/library/postgres image -> truenas-nfs-media vztmpl).
 */

variable "vmid" {
  type = number
  validation {
    condition     = var.vmid >= 200 && var.vmid <= 899
    error_message = "vmid must be in apps band 200–899."
  }
  default = 230
}

variable "name" {
  type    = string
  default = "misc-core-postgres"
}

variable "node" {
  type = string
}

variable "bridge" {
  type = string
}

variable "storage" {
  type        = string
  description = "HA-capable shared storage for rootfs + PGDATA mount (truenas-nfs-pve)."
}

variable "oci_datastore_id" {
  type        = string
  description = "PVE storage that accepts vztmpl/OCI pulls (truenas-nfs-media)."
  default     = "truenas-nfs-media"
}

variable "ha_nodes" {
  type        = list(string)
  description = "PVE nodes for HA node-affinity (PVE 9+; replaces legacy ha_group)."

  validation {
    condition     = length(var.ha_nodes) > 0
    error_message = "ha_nodes must list at least one cluster node."
  }
}

variable "lan_gateway" {
  type = string
}

variable "lan_cidr" {
  type        = string
  description = "Used to validate ipv4_address is inside the lab LAN."
}

variable "ipv4_address" {
  type        = string
  description = "Static LAN address as CIDR (host bits + mask matching lan)."
  default     = "172.16.20.10/16"
}

variable "dns_servers" {
  type    = list(string)
  default = ["172.16.0.1"]
}

variable "manage" {
  type        = bool
  description = "When true, pull OCI image and create the Proxmox CT."
  default     = false
}

variable "tags" {
  type = list(string)
  # Proxmox rejects '=' and other specials; keep alphanumeric / . _ -
  default = [
    "project-misc-core",
    "role-postgres",
    "env-lab",
  ]

  validation {
    condition = alltrue([
      for t in var.tags : can(regex("^[A-Za-z0-9][A-Za-z0-9._-]*$", t))
    ])
    error_message = "Each tag must match ^[A-Za-z0-9][A-Za-z0-9._-]*$ (Proxmox rejects characters like '=')."
  }
}

variable "postgres_port" {
  type    = number
  default = 5432
}

variable "postgres_oci_reference" {
  type        = string
  description = "OCI image reference (Docker Hub official postgres). Pin a major/minor tag."
  default     = "docker.io/library/postgres:18"
}

variable "postgres_oci_file_name" {
  type        = string
  description = "Stored vztmpl filename on oci_datastore_id."
  default     = "postgres-18-oci.tar"
}

variable "postgres_oci_gosu_version" {
  type        = string
  description = "GOSU_VERSION from the pinned postgres OCI image (keep in sync on image bumps)."
  default     = "1.19"
}

variable "postgres_oci_pg_version" {
  type        = string
  description = "PG_VERSION from the pinned postgres OCI image (keep in sync on image bumps)."
  default     = "18.6-1.pgdg13+2"
}

variable "postgres_user" {
  type        = string
  description = "POSTGRES_USER (superuser created on first init)."
  default     = "postgres"
}

variable "postgres_db" {
  type        = string
  description = "POSTGRES_DB created on first init."
  default     = "postgres"
}

variable "backup_enabled" {
  type        = bool
  description = "Manage a Proxmox cluster backup job (vzdump) for the Postgres CT."
  default     = true
}

variable "backup_storage" {
  type        = string
  description = "PVE storage ID with content type backup (truenas-nfs-logs from cluster facts)."
  default     = "truenas-nfs-logs"
}

variable "backup_schedule" {
  type        = string
  description = "Backup schedule in systemd calendar event format (default: daily 02:30)."
  default     = "02:30"
}

variable "backup_prune" {
  type        = map(string)
  description = "Retention (prune-backups keep policies) for the Postgres CT backups."
  default = {
    keep-daily  = "7"
    keep-weekly = "4"
  }
}

variable "root_disk_gb" {
  type        = number
  description = "CT rootfs size (GiB). PGDATA lives on a separate mount."
  default     = 16
}

variable "data_disk_gb" {
  type        = number
  description = "Persistent PGDATA volume size (GiB) on HA storage."
  default     = 128
}

variable "credential_rotation_epoch" {
  type        = number
  description = <<-EOT
    Bump to regenerate POSTGRES_PASSWORD in Terraform state and CT env.
    Official image only applies POSTGRES_PASSWORD on first init of an empty
    PGDATA volume — after data exists, also run ALTER ROLE inside the CT
    (see credentials_rotation output).
  EOT
  default     = 1
}

variable "password_length" {
  type    = number
  default = 32
}

variable "guest_replace_generation" {
  type        = number
  description = <<-EOT
    Bump to force destroy/recreate of the CT via replace_triggered_by.
    Required when migrating disk layout (PVE cannot shrink rootfs; Debian LXC
    128G → OCI 16G root + 128G PGDATA mount).

    Note: the first apply that *creates* terraform_data.guest_replace does not
    replace an already-managed CT — only a later change to this value does.
    After a failed in-place shrink, bump this (default already advanced for the
    OCI cutover) so the next apply destroys and recreates CT 230.

    The CT has lifecycle.prevent_destroy, so a bump FAILS the plan until the
    guard is removed in a dedicated PR (README "Data safety / break-glass").
  EOT
  default     = 3
}

variable "timeout_delete" {
  type        = number
  description = <<-EOT
    Seconds for CT destroy/replace. BPG force-stops the container before delete
    (Shutdown with ForceStop); keep this above the PVE force window.
  EOT
  default     = 300
}

variable "timeout_create" {
  type        = number
  description = "Seconds for CT create/start (OCI pull + first boot can be slow)."
  default     = 3600
}

variable "protection" {
  type        = bool
  description = "Enable Proxmox delete/destroy protection on the PostgreSQL CT."
  default     = false
}

locals {
  lan_prefix_len = split("/", var.lan_cidr)[1]
  guest_host     = cidrhost(var.ipv4_address, 0)
  guest_network  = cidrhost("${local.guest_host}/${local.lan_prefix_len}", 0)
  lan_network    = cidrhost(var.lan_cidr, 0)
  static_ip      = var.ipv4_address != "dhcp"

  # Injected into CT conf (pmxcfs-replicated). Sensitive values also live in TF state.
  # Postgres 18+: do NOT set PGDATA to /var/lib/postgresql/data (image default is
  # /var/lib/postgresql/<major>/docker; VOLUME is /var/lib/postgresql).
  #
  # OCI caveat (bpg/terraform-provider-proxmox#2789): PVE applies image env on
  # create and ignores Terraform environment_variables until a later update.
  # Official postgres entrypoint exits immediately without POSTGRES_PASSWORD, so
  # HA (state=started) rapidly vzstart-loops. Merge image defaults + secrets so
  # the update pass sets a complete env map and does not delete PATH/PGDATA/etc.
  postgres_major      = try(regex("postgres:([0-9]+)", var.postgres_oci_reference)[0], "18")
  postgres_data_mount = "/var/lib/postgresql"
  postgres_pgdata     = "/var/lib/postgresql/${local.postgres_major}/docker"

  postgres_oci_image_env = {
    PATH         = "/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:/usr/lib/postgresql/${local.postgres_major}/bin"
    GOSU_VERSION = var.postgres_oci_gosu_version
    LANG         = "en_US.utf8"
    PG_MAJOR     = local.postgres_major
    PG_VERSION   = var.postgres_oci_pg_version
    PGDATA       = local.postgres_pgdata
  }
  postgres_env = merge(local.postgres_oci_image_env, {
    POSTGRES_USER     = var.postgres_user
    POSTGRES_DB       = var.postgres_db
    POSTGRES_PASSWORD = random_password.postgres.result
  })

  # First listed node gets highest priority; non-strict allows failover elsewhere.
  ha_node_priorities = {
    for idx, n in var.ha_nodes : n => length(var.ha_nodes) - idx
  }

  planned_guest = {
    vmid             = var.vmid
    name             = var.name
    node             = var.node
    bridge           = var.bridge
    storage          = var.storage
    oci_datastore_id = var.oci_datastore_id
    oci_reference    = var.postgres_oci_reference
    cores            = 2
    memory_mb        = 4096
    root_disk_gb     = var.root_disk_gb
    data_disk_gb     = var.data_disk_gb
    tags             = var.tags
    managed          = var.manage
    ipv4_address     = var.ipv4_address
    ipv4_gateway     = var.lan_gateway
    ha_enabled       = true
    ha_nodes         = var.ha_nodes
    ha_rule          = "misc-core-ct-${var.vmid}"
    firewall         = true
    protection       = var.protection
    unprivileged     = true
    phase            = var.manage ? "live" : "stub"
    guest_kind       = "oci-lxc"
    egress_policy    = "lan_reachable; deny_wan_except_updates (enforce on pfSense / PVE FW)"
    credential_store = "tf_state_sensitive + proxmox_ct_environment (pmxcfs)"
  }

  postgres = {
    role               = "postgresql"
    image              = var.postgres_oci_reference
    listen_intent      = "bind LAN only (do not expose WAN)"
    port               = var.postgres_port
    user               = var.postgres_user
    database           = var.postgres_db
    data_path          = local.postgres_pgdata
    data_mount         = local.postgres_data_mount
    bootstrap          = "Official OCI image initializes on first start when PGDATA is empty (18+: under /var/lib/postgresql/18/docker)."
    egress_enforcement = "NIC firewall flag on; WAN deny-except-updates must be implemented on pfSense (VMID 100) / edge FW — see stacks/misc-core README."
  }
}
check "guest_ip_in_lan_cidr" {
  assert {
    condition     = local.guest_network == local.lan_network
    error_message = "ipv4_address host must be inside lan_cidr."
  }
}

check "gateway_required_for_static_ip" {
  assert {
    condition     = !local.static_ip || var.lan_gateway != null
    error_message = "Static ipv4_address requires lan_gateway."
  }
}

resource "random_password" "postgres" {
  length           = var.password_length
  special          = true
  override_special = "!#$%&*()-_=+[]{}<>:?"
  min_lower        = 2
  min_upper        = 2
  min_numeric      = 2
  min_special      = 2

  keepers = {
    rotation_epoch = var.credential_rotation_epoch
  }
}

resource "proxmox_oci_image" "postgres" {
  count = var.manage ? 1 : 0

  node_name           = var.node
  datastore_id        = var.oci_datastore_id
  reference           = var.postgres_oci_reference
  file_name           = var.postgres_oci_file_name
  overwrite           = false
  overwrite_unmanaged = true
  upload_timeout      = 900
}

# Bump guest_replace_generation to replace the CT (PVE cannot shrink rootfs in-place).
# Creating this resource alone does not replace an existing CT; changing input does.
resource "terraform_data" "guest_replace" {
  count = var.manage ? 1 : 0

  triggers_replace = [var.guest_replace_generation]
  input            = var.guest_replace_generation
}

resource "proxmox_virtual_environment_container" "postgres" {
  count = var.manage ? 1 : 0

  description = "misc-core PostgreSQL OCI CT (HA, LAN-only intent)"
  tags        = sort(var.tags)
  node_name   = var.node
  vm_id       = var.vmid
  # OCI create ignores environment_variables (bpg#2789). Create stopped so we do not
  # wait forever for "running"; HA starts the guest after oci_env_bootstrap patches env.
  started       = false
  unprivileged  = true
  protection    = var.protection
  start_on_boot = true

  # Replace/destroy: BPG always Shutdown(ForceStop=true) before delete (no CT stop_on_destroy).
  timeout_delete   = var.timeout_delete
  timeout_create   = var.timeout_create
  purge_on_destroy = true

  # OCI app containers: nesting often required for image runtime quirks.
  features {
    nesting = true
  }

  # Pin OCI-derived console defaults so updates do not null/drift them (bpg#2789).
  console {
    enabled   = true
    type      = "console"
    tty_count = 2
  }

  cpu {
    cores = 2
  }

  memory {
    dedicated = 4096
    swap      = 0
  }

  disk {
    datastore_id = var.storage
    size         = var.root_disk_gb
  }

  # Persist Postgres files on HA shared storage (PG 18+ VOLUME is /var/lib/postgresql).
  mount_point {
    volume = var.storage
    size   = "${var.data_disk_gb}G"
    path   = local.postgres_data_mount
    backup = true
  }

  network_interface {
    name     = "eth0"
    bridge   = var.bridge
    firewall = true
    # OCI app containers have no guest netinit; host must apply IP/gw (PVE 9.1+).
    # Without this, eth0 stays DOWN and postgres is unreachable despite listening.
    host_managed = true
  }

  initialization {
    hostname = var.name
    # Pin image entrypoint so provider update does not clear it (bpg#2789).
    entrypoint = "docker-entrypoint.sh postgres"
    dns {
      servers = var.dns_servers
    }
    ip_config {
      ipv4 {
        address = var.ipv4_address
        gateway = local.static_ip ? var.lan_gateway : null
      }
    }
  }

  operating_system {
    template_file_id = proxmox_oci_image.postgres[0].id
    type             = "unmanaged"
  }

  # Stored in CT config on the Proxmox cluster (pmxcfs). Also in TF state as sensitive.
  # Must include OCI image env keys (merged in local.postgres_env); see locals comment.
  environment_variables = local.postgres_env

  depends_on = [proxmox_oci_image.postgres]

  lifecycle {
    # Data safety: PGDATA lives on this CT's mount_point volume and purge_on_destroy
    # removes CT-owned volumes, so any destroy/replace is data loss. Fail the plan
    # instead of deleting. Intentional replace: see README "Data safety / break-glass".
    prevent_destroy = true

    # HA owns power state; ignore Read(started=running) vs config(false) drift.
    # The whole operating_system block only matters at create (template + OS type).
    # Ignoring just template_file_id is not enough: (1) if proxmox_oci_image is missing
    # from state it plans as "create" and the id becomes unknown, and (2) `terraform
    # import` does not populate this block at all, so the config block plans as an
    # addition that forces replacement. Both would replace a healthy CT (seen
    # 2026-12-04: destroyed CT 230, then the re-import plan tried it again).
    ignore_changes = [
      started,
      operating_system,
    ]
    replace_triggered_by = [
      terraform_data.guest_replace[0],
    ]
  }
}

# POST-create env PUT so postgres has POSTGRES_* before HA starts the CT (bpg#2789).
resource "terraform_data" "oci_env_bootstrap" {
  count = var.manage ? 1 : 0

  input = {
    id    = proxmox_virtual_environment_container.postgres[0].id
    node  = var.node
    vmid  = var.vmid
    epoch = var.credential_rotation_epoch
    gen   = var.guest_replace_generation
  }

  provisioner "local-exec" {
    when        = create
    interpreter = ["python3"]
    command     = "${path.module}/scripts/patch_oci_ct_env.py"
    environment = {
      CT_NODE     = var.node
      CT_VMID     = tostring(var.vmid)
      CT_ENV_JSON = jsonencode(local.postgres_env)
      # PROXMOX_VE_ENDPOINT / PROXMOX_VE_API_TOKEN / PROXMOX_VE_INSECURE from Terraformer apply env.
    }
  }

  depends_on = [proxmox_virtual_environment_container.postgres]

  lifecycle {
    replace_triggered_by = [
      terraform_data.guest_replace[0],
    ]
  }
}

resource "proxmox_haresource" "postgres" {
  count = var.manage ? 1 : 0

  # PVE 9+: do not set group — HA groups were migrated to rules.
  resource_id = "ct:${var.vmid}"
  state       = "started"
  comment     = "Managed by papita-terraform-proxmox-lab (misc-core OCI postgres)"

  depends_on = [
    proxmox_virtual_environment_container.postgres,
    terraform_data.oci_env_bootstrap,
  ]

  # Tear down HA with the CT on guest_replace so HA cannot keep/restart it mid-destroy.
  lifecycle {
    replace_triggered_by = [
      terraform_data.guest_replace[0],
    ]
  }
}

resource "proxmox_harule" "postgres" {
  count = var.manage ? 1 : 0

  rule      = "misc-core-ct-${var.vmid}"
  type      = "node-affinity"
  comment   = "Managed by papita-terraform-proxmox-lab (misc-core OCI postgres)"
  resources = [proxmox_haresource.postgres[0].resource_id]
  nodes     = local.ha_node_priorities
  strict    = false

  depends_on = [proxmox_haresource.postgres]

  lifecycle {
    replace_triggered_by = [
      terraform_data.guest_replace[0],
    ]
  }
}

# Declarative vzdump job so the DB always has a restore point. On 2026-12-04 CT 230
# was destroyed with no backup anywhere (truenas-nfs-logs was empty). PGDATA is a
# mount_point with backup = true, so it is included. LXC on NFS-backed raw volumes
# cannot snapshot: vzdump falls back to suspend mode (short pause during rsync).
# Same-NAS backups guard against accidental destroy, not NAS loss; keep a logical
# pg_dump off-box as well. Needs VM.Backup + Datastore.AllocateSpace on the token.
resource "proxmox_backup_job" "postgres" {
  count = var.manage && var.backup_enabled ? 1 : 0

  id             = "misc-core-pg-${var.vmid}"
  comment        = "Managed by papita-terraform-proxmox-lab (misc-core OCI postgres)"
  schedule       = var.backup_schedule
  storage        = var.backup_storage
  vmid           = [tostring(var.vmid)]
  mode           = "snapshot"
  compress       = "zstd"
  enabled        = true
  repeat_missed  = true
  prune_backups  = var.backup_prune
  notes_template = "{{guestname}} ({{vmid}}) on {{node}}"

  depends_on = [proxmox_virtual_environment_container.postgres]
}

output "planned_guest" {
  description = "Normalized OCI/LXC guest request (stub or live)."
  value       = local.planned_guest
}

output "postgres" {
  description = "PostgreSQL OCI runtime intent (non-secret)."
  value       = local.postgres
}

output "postgres_credentials" {
  description = "Generated DB credentials (sensitive). Prefer TF state / CT env; do not commit."
  sensitive   = true
  value = {
    username         = var.postgres_user
    password         = random_password.postgres.result
    database         = var.postgres_db
    port             = var.postgres_port
    host             = local.guest_host
    rotation_epoch   = var.credential_rotation_epoch
    storage_backends = ["terraform_state_sensitive", "proxmox_ct_environment_pmxcfs"]
  }
}

output "credentials_rotation" {
  description = "How to rotate POSTGRES_PASSWORD after PGDATA is initialized."
  value = {
    bump_variable = "credential_rotation_epoch"
    effect        = "Regenerates random_password, updates TF state + CT environment_variables (pmxcfs)."
    limitation    = "Official postgres image ignores POSTGRES_PASSWORD when PGDATA already exists."
    follow_up     = "Inside the CT (or via LAN client as superuser): ALTER ROLE \"${var.postgres_user}\" WITH PASSWORD '<new>'; then restart CT if needed."
  }
}

output "oci_image_id" {
  description = "Pulled OCI vztmpl volume id when manage=true."
  value       = try(proxmox_oci_image.postgres[0].id, null)
}

output "vmid" {
  value = var.vmid
}

output "name" {
  value = var.name
}

output "vm_id" {
  description = "Created container id when manage=true."
  value       = try(proxmox_virtual_environment_container.postgres[0].vm_id, null)
}

output "ha_resource_id" {
  description = "HA resource id when enrolled."
  value       = try(proxmox_haresource.postgres[0].resource_id, null)
}

output "ha_rule" {
  description = "HA node-affinity rule id when enrolled (PVE 9+)."
  value       = try(proxmox_harule.postgres[0].rule, null)
}

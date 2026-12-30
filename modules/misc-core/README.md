# misc-core

Composed module for lab **core misc** services. Ships an **HA PostgreSQL OCI
application container** (Proxmox VE 9.1+ / `proxmox_oci_image`) from the official
[`postgres`](https://hub.docker.com/_/postgres) image.

| Spec | Value |
|------|--------|
| CPU / RAM | 2 / 4 GiB |
| Rootfs | 16 GiB on HA storage (`truenas-nfs-main`) |
| PGDATA mount | 128 GiB on HA storage at `/var/lib/postgresql` (18+: data under `…/18/docker`) |
| OCI pull store | `truenas-nfs-media` (vztmpl) |
| Default image | `docker.io/library/postgres:18` |
| HA | node-affinity rule via `ha_nodes` (PVE 9+) |
| Network | static LAN + gateway from facts |
| NIC FW | enabled (egress policy enforced on edge) |

## Credentials

- `random_password` generates `POSTGRES_PASSWORD` (sensitive TF state).
- Same value is injected as CT `environment_variables` (replicated via Proxmox pmxcfs), **merged with official image env** (`PATH`, `PGDATA`, `PG_VERSION`, …) so updates do not delete OCI defaults.
- Sensitive output: `postgres_credentials`.
- Rotation: bump `credential_rotation_epoch`, then `ALTER ROLE` if PGDATA already exists (see `credentials_rotation` output). Official image ignores `POSTGRES_PASSWORD` after first init.

### OCI create caveat (CT start/stop loop)

Proxmox applies the OCI image env on **create** and may ignore Terraform
`environment_variables` until an **update** ([bpg#2789](https://github.com/bpg/terraform-provider-proxmox/issues/2789)).
Without `POSTGRES_PASSWORD`, the official entrypoint exits immediately.

This module:

1. Creates the CT with `started = false` (avoids Terraformer hanging on
   `timeout while waiting for container … running`).
2. Runs `scripts/patch_oci_ct_env.py` via `terraform_data.oci_env_bootstrap`
   (PUT `/config` env using `PROXMOX_VE_*` from the apply environment).
3. Enrolls HA (`state = started`) only after that patch so the first start has
   `POSTGRES_*`.
4. Uses `lifecycle.ignore_changes = [started]` so HA owns power without TF drift.
5. Sets `network_interface.host_managed = true` so PVE applies static IP/gw
   (OCI entrypoint does not bring up `eth0`).

Do **not** bump `guest_replace_generation` solely to “fix” missing env —
recreate hits the same create path; the bootstrap provisioner is the fix.

## Migration note

> Historical. The CT is now guarded by `prevent_destroy`; a generation bump fails
> the plan until the guard is lifted (see "Data safety / break-glass" below).

Replacing the previous Debian LXC at VMID 230 with this OCI CT is a **replace**
(PVE cannot shrink the existing 128G rootfs to 16G). Bump
`guest_replace_generation` so Terraform destroys and recreates the guest with
16G root + 128G PGDATA mount.

`replace_triggered_by` fires when `terraform_data.guest_replace` **changes**, not
when it is first created. If a prior apply created the trigger resource but left
the CT as Debian (in-place shrink failed), bump the generation again (current
default is `3`) and re-apply. Back up any data first; empty PGDATA is required
for image init.

## Data safety / break-glass

The Postgres CT is guarded because PGDATA lives on a CT-owned volume and
`purge_on_destroy = true` deletes it on destroy:

- `lifecycle.prevent_destroy = true`: any plan that would destroy or replace the
  CT (including `guest_replace_generation` bumps and `manage=false`) **fails**
  instead of deleting data.
- `ignore_changes` on the whole `operating_system` block: it only matters at
  create. Without this, a missing `proxmox_oci_image` in state (plans as
  "create", id unknown) force-replaces a healthy CT, and so does a `terraform
  import`ed CT (import does not populate the block, so the config block plans as
  an addition).

**Intentional replace** (disk layout change, rotation, decommission): take a
`vzdump`/`pg_dump` backup and verify it restores, then in a dedicated PR remove
`prevent_destroy`, bump `guest_replace_generation`, apply, and restore the guard
in a follow-up PR.

**Recover after the CT was lost or restored out-of-band** (state no longer
matches Proxmox). Restore the CT first (e.g. `pct restore 230 <vzdump archive>`
or from a TrueNAS ZFS snapshot), then bring it into state before any apply, from
`stacks/misc-core/infra` with the Terraformer backend and environment:

```bash
terraform import 'module.postgres.proxmox_virtual_environment_container.postgres[0]' pve-001/230
terraform import 'module.postgres.proxmox_haresource.postgres[0]' ct:230
terraform import 'module.postgres.proxmox_harule.postgres[0]' misc-core-ct-230
terraform import 'module.postgres.proxmox_oci_image.postgres[0]' pve-001:truenas-nfs-media:vztmpl/postgres-18-oci.tar  # only if the file exists
terraform plan -var=manage=true   # must show 0 destroys before any apply
```

Adjust node and IDs to the live values, confirm each import ID format against the
`bpg/proxmox` v0.123.1 docs (the OCI image one especially), and read the plan
before applying.

### Backups

`proxmox_backup_job.postgres` (`backup_enabled`, default on; skipped for PR-sandbox
guests) runs daily 02:30 to `truenas-nfs-logs` with `keep-daily=7`, `keep-weekly=4`
(zstd). PGDATA is a `backup = true` mount, so it is included. LXC volumes on
NFS-backed raw images cannot snapshot, so `vzdump` falls back to suspend mode (a
short pause while it rsyncs). The token behind Terraform needs `VM.Backup` and
`Datastore.AllocateSpace` on the backup storage.

Known slowness: vzdump stages its rsync copy in a temp dir on the target storage.
With an NFS target it disables xattr/ACL and was observed copying only ~190 MB in
24 minutes (2026-12-04, manual run to `truenas-nfs-logs`). Set `tmpdir: /var/tmp`
(local disk) in `/etc/vzdump.conf` on the PVE nodes if the scheduled job overruns.

Suspend-mode staging on NFS also fails the archive. `lxc-usernsexec` tar cannot
read `0700` directories owned by non-root container users when the staged copy is
on NFS (`/var/lib/postgresql/18/docker`, `/var/cache/apt/archives/partial`). The
same tar succeeds when that copy is on local disk. `scripts/install-pg-backup.sh`
sets `tmpdir: /var/tmp/vzdump` in `/etc/vzdump.conf` and installs
`scripts/papita-pg-basebackup.sh`, a 01:15 UTC `pg_basebackup` of CT 230 into
`dump/pg-basebackup` on the logs storage, kept for 7 days. Run the installer on
every PVE node. Only the node that is running CT 230 writes the backup.

These backups live on the same NAS: they protect against an accidental destroy,
not against losing the NAS. Keep an off-box logical `pg_dump` too. Verify with a
test restore (`pct restore`) before relying on it.

Side effects of the guard:

- Changing `postgres_oci_reference` (image bump) no longer replaces the CT,
  because the `operating_system` block is ignored. Upgrade deliberately: backup, lift the
  guard, replace, restore the guard (major versions also need `pg_upgrade` or
  dump/restore, since PGDATA is version-specific).
- The superseded PR-sandbox flow (`tf-sandbox-cleanup`, VMIDs 850-899) runs
  `terraform destroy` against this module and is blocked by `prevent_destroy`.
  Remove those guests manually if it is ever re-enabled.

<!-- BEGIN_TF_DOCS -->
misc-core — lab "core" misc services.
Default asset: HA PostgreSQL OCI application container on LAN
(official docker.io/library/postgres image -> truenas-nfs-media vztmpl).

## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_proxmox"></a> [proxmox](#requirement\_proxmox) | ~> 0.125.1 |
| <a name="requirement_random"></a> [random](#requirement\_random) | ~> 3.6 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_proxmox"></a> [proxmox](#provider\_proxmox) | 0.125.2 |
| <a name="provider_random"></a> [random](#provider\_random) | 3.9.1 |
| <a name="provider_terraform"></a> [terraform](#provider\_terraform) | n/a |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [proxmox_backup_job.postgres](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/backup_job) | resource |
| [proxmox_haresource.postgres](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/haresource) | resource |
| [proxmox_harule.postgres](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/harule) | resource |
| [proxmox_oci_image.postgres](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/oci_image) | resource |
| [proxmox_virtual_environment_container.postgres](https://registry.terraform.io/providers/bpg/proxmox/latest/docs/resources/virtual_environment_container) | resource |
| [random_password.postgres](https://registry.terraform.io/providers/hashicorp/random/latest/docs/resources/password) | resource |
| [terraform_data.guest_replace](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |
| [terraform_data.oci_env_bootstrap](https://registry.terraform.io/providers/hashicorp/terraform/latest/docs/resources/data) | resource |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_backup_enabled"></a> [backup\_enabled](#input\_backup\_enabled) | Manage a Proxmox cluster backup job (vzdump) for the Postgres CT. | `bool` | `true` | no |
| <a name="input_backup_prune"></a> [backup\_prune](#input\_backup\_prune) | Retention (prune-backups keep policies) for the Postgres CT backups. | `map(string)` | <pre>{<br/>  "keep-daily": "7",<br/>  "keep-weekly": "4"<br/>}</pre> | no |
| <a name="input_backup_schedule"></a> [backup\_schedule](#input\_backup\_schedule) | Backup schedule in systemd calendar event format (default: daily 02:30). | `string` | `"02:30"` | no |
| <a name="input_backup_storage"></a> [backup\_storage](#input\_backup\_storage) | PVE storage ID with content type backup (truenas-nfs-logs from cluster facts). | `string` | `"truenas-nfs-logs"` | no |
| <a name="input_bridge"></a> [bridge](#input\_bridge) | n/a | `string` | n/a | yes |
| <a name="input_credential_rotation_epoch"></a> [credential\_rotation\_epoch](#input\_credential\_rotation\_epoch) | Bump to regenerate POSTGRES\_PASSWORD in Terraform state and CT env.<br/>Official image only applies POSTGRES\_PASSWORD on first init of an empty<br/>PGDATA volume — after data exists, also run ALTER ROLE inside the CT<br/>(see credentials\_rotation output). | `number` | `1` | no |
| <a name="input_data_disk_gb"></a> [data\_disk\_gb](#input\_data\_disk\_gb) | Persistent PGDATA volume size (GiB) on HA storage. | `number` | `128` | no |
| <a name="input_dns_servers"></a> [dns\_servers](#input\_dns\_servers) | n/a | `list(string)` | <pre>[<br/>  "172.16.0.1"<br/>]</pre> | no |
| <a name="input_guest_replace_generation"></a> [guest\_replace\_generation](#input\_guest\_replace\_generation) | Bump to force destroy/recreate of the CT via replace\_triggered\_by.<br/>Required when migrating disk layout (PVE cannot shrink rootfs; Debian LXC<br/>128G → OCI 16G root + 128G PGDATA mount).<br/><br/>Note: the first apply that *creates* terraform\_data.guest\_replace does not<br/>replace an already-managed CT — only a later change to this value does.<br/>After a failed in-place shrink, bump this (default already advanced for the<br/>OCI cutover) so the next apply destroys and recreates CT 230.<br/><br/>The CT has lifecycle.prevent\_destroy, so a bump FAILS the plan until the<br/>guard is removed in a dedicated PR (README "Data safety / break-glass"). | `number` | `3` | no |
| <a name="input_ha_nodes"></a> [ha\_nodes](#input\_ha\_nodes) | PVE nodes for HA node-affinity (PVE 9+; replaces legacy ha\_group). | `list(string)` | n/a | yes |
| <a name="input_ipv4_address"></a> [ipv4\_address](#input\_ipv4\_address) | Static LAN address as CIDR (host bits + mask matching lan). | `string` | `"172.16.20.10/16"` | no |
| <a name="input_lan_cidr"></a> [lan\_cidr](#input\_lan\_cidr) | Used to validate ipv4\_address is inside the lab LAN. | `string` | n/a | yes |
| <a name="input_lan_gateway"></a> [lan\_gateway](#input\_lan\_gateway) | n/a | `string` | n/a | yes |
| <a name="input_manage"></a> [manage](#input\_manage) | When true, pull OCI image and create the Proxmox CT. | `bool` | `false` | no |
| <a name="input_name"></a> [name](#input\_name) | n/a | `string` | `"misc-core-postgres"` | no |
| <a name="input_node"></a> [node](#input\_node) | n/a | `string` | n/a | yes |
| <a name="input_oci_datastore_id"></a> [oci\_datastore\_id](#input\_oci\_datastore\_id) | PVE storage that accepts vztmpl/OCI pulls (truenas-nfs-media). | `string` | `"truenas-nfs-media"` | no |
| <a name="input_password_length"></a> [password\_length](#input\_password\_length) | n/a | `number` | `32` | no |
| <a name="input_postgres_db"></a> [postgres\_db](#input\_postgres\_db) | POSTGRES\_DB created on first init. | `string` | `"postgres"` | no |
| <a name="input_postgres_oci_file_name"></a> [postgres\_oci\_file\_name](#input\_postgres\_oci\_file\_name) | Stored vztmpl filename on oci\_datastore\_id. | `string` | `"postgres-18-oci.tar"` | no |
| <a name="input_postgres_oci_gosu_version"></a> [postgres\_oci\_gosu\_version](#input\_postgres\_oci\_gosu\_version) | GOSU\_VERSION from the pinned postgres OCI image (keep in sync on image bumps). | `string` | `"1.19"` | no |
| <a name="input_postgres_oci_pg_version"></a> [postgres\_oci\_pg\_version](#input\_postgres\_oci\_pg\_version) | PG\_VERSION from the pinned postgres OCI image (keep in sync on image bumps). | `string` | `"18.6-1.pgdg13+2"` | no |
| <a name="input_postgres_oci_reference"></a> [postgres\_oci\_reference](#input\_postgres\_oci\_reference) | OCI image reference (Docker Hub official postgres). Pin a major/minor tag. | `string` | `"docker.io/library/postgres:18"` | no |
| <a name="input_postgres_port"></a> [postgres\_port](#input\_postgres\_port) | n/a | `number` | `5432` | no |
| <a name="input_postgres_user"></a> [postgres\_user](#input\_postgres\_user) | POSTGRES\_USER (superuser created on first init). | `string` | `"postgres"` | no |
| <a name="input_protection"></a> [protection](#input\_protection) | Enable Proxmox delete/destroy protection on the PostgreSQL CT. | `bool` | `false` | no |
| <a name="input_root_disk_gb"></a> [root\_disk\_gb](#input\_root\_disk\_gb) | CT rootfs size (GiB). PGDATA lives on a separate mount. | `number` | `16` | no |
| <a name="input_storage"></a> [storage](#input\_storage) | HA-capable shared storage for rootfs + PGDATA mount (truenas-nfs-pve). | `string` | n/a | yes |
| <a name="input_tags"></a> [tags](#input\_tags) | n/a | `list(string)` | <pre>[<br/>  "project-misc-core",<br/>  "role-postgres",<br/>  "env-lab"<br/>]</pre> | no |
| <a name="input_timeout_create"></a> [timeout\_create](#input\_timeout\_create) | Seconds for CT create/start (OCI pull + first boot can be slow). | `number` | `3600` | no |
| <a name="input_timeout_delete"></a> [timeout\_delete](#input\_timeout\_delete) | Seconds for CT destroy/replace. BPG force-stops the container before delete<br/>(Shutdown with ForceStop); keep this above the PVE force window. | `number` | `300` | no |
| <a name="input_vmid"></a> [vmid](#input\_vmid) | n/a | `number` | `230` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_credentials_rotation"></a> [credentials\_rotation](#output\_credentials\_rotation) | How to rotate POSTGRES\_PASSWORD after PGDATA is initialized. |
| <a name="output_ha_resource_id"></a> [ha\_resource\_id](#output\_ha\_resource\_id) | HA resource id when enrolled. |
| <a name="output_ha_rule"></a> [ha\_rule](#output\_ha\_rule) | HA node-affinity rule id when enrolled (PVE 9+). |
| <a name="output_name"></a> [name](#output\_name) | n/a |
| <a name="output_oci_image_id"></a> [oci\_image\_id](#output\_oci\_image\_id) | Pulled OCI vztmpl volume id when manage=true. |
| <a name="output_planned_guest"></a> [planned\_guest](#output\_planned\_guest) | Normalized OCI/LXC guest request (stub or live). |
| <a name="output_postgres"></a> [postgres](#output\_postgres) | PostgreSQL OCI runtime intent (non-secret). |
| <a name="output_postgres_credentials"></a> [postgres\_credentials](#output\_postgres\_credentials) | Generated DB credentials (sensitive). Prefer TF state / CT env; do not commit. |
| <a name="output_vm_id"></a> [vm\_id](#output\_vm\_id) | Created container id when manage=true. |
| <a name="output_vmid"></a> [vmid](#output\_vmid) | n/a |
<!-- END_TF_DOCS -->

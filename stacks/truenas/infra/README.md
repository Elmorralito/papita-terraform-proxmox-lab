# stacks/truenas/infra

Terraform adoption of live TrueNAS SCALE objects, maintained through GitHub
Terraformer. This stack imports child datasets, NFS shares, scrub tasks,
snapshot tasks, USB datasets, and local snapshot replication tasks. It does
not create pools, apps, or PVE NFS storage IDs.

Live pool roles after the 2026-12-22 recreate: `main_data_storage` is the
internal 1.8 TiB mirror and keeps HA NFS, logs, plus `k8s-csi`;
`usb_snapshots` is the USB 3.6 TiB mirror that holds the ISO store, CT
templates, OCI images, and snapshot replicas; `core-components` stays the
apps pool. Pools remain data sources. The scrub
task IDs are 1 (`core-components`), 3 (`main_data_storage`), and 4
(`usb_snapshots`). Shares 5, 8, and 12 export the `main_data_storage` paths.
Shares 9-11 export the USB CT template, OCI image, and ISO datasets.

This stack adopts `usb_snapshots/iso`, `usb_snapshots/ct-templates`,
`usb_snapshots/oci-images`, `usb_snapshots/core-components`,
`usb_snapshots/main_data_storage`, and
`usb_snapshots/main_data_storage/logs`. Local PUSH replication tasks
`usb-core-components`, `usb-main-data-storage`, and `usb-logs` send the
matching periodic snapshots onto those replica datasets (`auto=true`,
retention SOURCE). `k8s-csi` is not replicated. CT templates, OCI images,
and ISO live on USB and have no snapshot tasks. Logs stay exported from
`main_data_storage/logs`. PVE media and ISO now mount USB. This stack retires
`main_data_storage/ct-templates`, `main_data_storage/oci-images`, and shares
6-7; share 8 keeps exporting logs from main. A TrueNAS cron job copies ISO files from the USB CT template dataset
onto `usb_snapshots/iso/template/iso`. Live cron jobs are the boot-pool
snapshot and SMART tests, so apply creates the ISO split job.

`cloud_backup.tf` declares TrueNAS Cloud Backup (restic) of a weekly system
config export and of snapshots of the critical `main_data_storage` datasets
to the S3 backup bucket from `stacks/app-object-storage`. The pool root has
child datasets, so a cron job copies its latest periodic snapshot into
`main_data_storage/cloud-snapshot-main` before the daily 04:00 UTC tasks.
Logs, PVE, and that staged root keep the last 7 restic snapshots. The config
export runs Sunday 02:40 UTC and its Cloud Backup task keeps 8 copies.
Postgres base-backup archives, USB media, `k8s-csi`, and `core-components`
are excluded. Tasks are created only when `cloud_backup_enabled` is true.
`.github/scripts/papita_export_truenas.sh` turns that on when the Terraformer
job can read `/papita/lab/cloud-backup/*` from AWS SSM Parameter Store.
The S3 key and restic password are SecureString parameters and write-only
Terraform inputs. `papita-tf-state` can read only that SSM path.

This stack also creates `main_data_storage/pve` with 64K recordsize, lz4,
`atime=OFF`, and `sync=STANDARD`, and exports that dataset. Guest disk moves
onto the new export, the PVE storage ID `truenas-nfs-pve`, and retirement of
the pool root export happen after apply, one guest at a time. NFS shares
allow the PVE node hosts and drop the lab `/16`. The pool root share also
allows the K8s worker hosts that mount `k8s-csi` through that export.
`maproot` stays root/root so PVE can write disk images; the host allow-list
is what scopes that mapping.

Periodic snapshot tasks: `core-components` weekly keep 1 week, recursive on,
and `allow_empty=false` to match the live task; `main_data_storage` every 8
hours (`*/8`) keep 48 hours, daily 01:15 UTC keep 14 days, weekly Sunday
01:15 UTC keep 8 weeks; `main_data_storage/logs` daily 01:15 UTC keep 14 days
and weekly Sunday 01:15 UTC keep 8 weeks. Snapshot copies land on the USB
replica datasets.
`main_data_storage/pve` uses the same 8-hour, daily, and weekly schedules as
`main_data_storage`. `k8s-csi`, `ct-templates`, `oci-images`, and the USB
ISO/CT/OCI datasets have no periodic snapshot tasks.

Provider pin: `1.6.2`. Releases 1.7+ identify datasets by ZFS guid via
`pool.dataset.query` `extra.properties=["guid"]`. On TrueNAS 25.04.2.6 that
guid lookup fails with ENOENT after `pool.dataset.get_instance` succeeds, so
dataset import cannot complete. 1.6.2 reads and imports datasets by name.
Revisit the pin after a live import plan on 25.10 succeeds.

Terraformer plans this stack on a PR and applies after a human comments
`terraformer apply`. PR 156 merged the HCL, but that apply skipped TrueNAS
because the pre-merge resolver only selected `live` spokes. A follow-up PR that
touches this stack is required before the `pve` dataset, ISO cron, and host
ACLs can land. Live plan/apply needs `adopt=true` and the repository secret
`TRUENAS_API_KEY`. Endpoint and NFS allow-list come from optional
`TRUENAS_ENDPOINT` / `TRUENAS_NFS_HOSTS` / `TRUENAS_NFS_DIRECT_HOSTS`,
otherwise from cluster-facts.
Review the PR plan before commenting apply.

```bash
# Offline validate (no NAS calls)
terraform init -backend=false
terraform validate

# Local live plan (CI/Terraformer is the apply path)
export TRUENAS_API_KEY=...   # never commit
terraform init -backend=false
terraform plan -var=adopt=true \
  -var=truenas_endpoint='wss://nas.example.internal/api/current' \
  -var='nfs_hosts=["192.0.2.11","192.0.2.12"]' \
  -var='nfs_direct_hosts=["192.0.2.31","192.0.2.32"]'
```

Pass the live NFS host allow-lists. The defaults are documentation addresses and will show as drift against the NAS.

CI uses `TRUENAS_ENDPOINT` when set; otherwise it builds the WebSocket URL from
the TrueNAS host in `modules/cluster-facts`.

<!-- BEGIN_TF_DOCS -->
## Requirements

| Name | Version |
| ---- | ------- |
| <a name="requirement_terraform"></a> [terraform](#requirement\_terraform) | >= 1.11.0 |
| <a name="requirement_truenas"></a> [truenas](#requirement\_truenas) | 1.6.2 |

## Providers

| Name | Version |
| ---- | ------- |
| <a name="provider_truenas"></a> [truenas](#provider\_truenas) | 1.6.2 |

## Modules

No modules.

## Resources

| Name | Type |
| ---- | ---- |
| [truenas_cloud_backup.critical](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/cloud_backup) | resource |
| [truenas_cloudsync_credentials.backup_s3](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/cloudsync_credentials) | resource |
| [truenas_cronjob.config_export](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/cronjob) | resource |
| [truenas_cronjob.iso_split](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/cronjob) | resource |
| [truenas_cronjob.stage_main_snapshot](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/cronjob) | resource |
| [truenas_dataset.child](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_dataset.cloud_snapshot_main](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_dataset.config_export](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_dataset.pve](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_dataset.usb_child](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_nfs_share.pve](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/nfs_share) | resource |
| [truenas_nfs_share.share](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/nfs_share) | resource |
| [truenas_nfs_share.usb](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/nfs_share) | resource |
| [truenas_periodic_snapshot_task.task](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/periodic_snapshot_task) | resource |
| [truenas_replication_task.usb](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/replication_task) | resource |
| [truenas_scrub_task.pool](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/scrub_task) | resource |
| [truenas_dataset.core_root](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/dataset) | data source |
| [truenas_dataset.main_root](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/dataset) | data source |
| [truenas_pool.core](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |
| [truenas_pool.main](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |
| [truenas_pool.usb](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_adopt"></a> [adopt](#input\_adopt) | When true, declare and import live TrueNAS datasets, NFS shares, scrub tasks, USB ISO/CT/OCI datasets, USB snapshot-replica datasets, local snapshot replication tasks, USB NFS shares 9-11, main\_data\_storage/pve, the ISO split cron job, host NFS ACLs, and periodic snapshot tasks. Default false keeps validate/plan offline. | `bool` | `false` | no |
| <a name="input_cloud_backup_bucket"></a> [cloud\_backup\_bucket](#input\_cloud\_backup\_bucket) | S3 bucket for TrueNAS Cloud Backup. Output backup\_bucket\_name from stacks/app-object-storage. | `string` | `""` | no |
| <a name="input_cloud_backup_enabled"></a> [cloud\_backup\_enabled](#input\_cloud\_backup\_enabled) | Create the TrueNAS Cloud Backup tasks. Enable only after the S3 backup bucket and backup-writer key exist. | `bool` | `false` | no |
| <a name="input_cloud_backup_region"></a> [cloud\_backup\_region](#input\_cloud\_backup\_region) | Region of the S3 backup bucket. | `string` | `"us-east-2"` | no |
| <a name="input_cloud_backup_restic_password"></a> [cloud\_backup\_restic\_password](#input\_cloud\_backup\_restic\_password) | Restic repository password for TrueNAS Cloud Backup. Never commit this value. | `string` | `""` | no |
| <a name="input_cloud_backup_s3_access_key_id"></a> [cloud\_backup\_s3\_access\_key\_id](#input\_cloud\_backup\_s3\_access\_key\_id) | Access key id for papita-lab-backup-writer. Never commit this value. | `string` | `""` | no |
| <a name="input_cloud_backup_s3_secret_access_key"></a> [cloud\_backup\_s3\_secret\_access\_key](#input\_cloud\_backup\_s3\_secret\_access\_key) | Secret access key for papita-lab-backup-writer. Never commit this value. | `string` | `""` | no |
| <a name="input_cloud_backup_secret_version"></a> [cloud\_backup\_secret\_version](#input\_cloud\_backup\_secret\_version) | Bump to resend the write-only cloud backup secrets. | `number` | `1` | no |
| <a name="input_nfs_direct_hosts"></a> [nfs\_direct\_hosts](#input\_nfs\_direct\_hosts) | Guest IPs that mount NFS directly, currently the K8s workers that reach k8s-csi through the pool root export. Added only to that root share. | `list(string)` | <pre>[<br/>  "192.0.2.31",<br/>  "192.0.2.32"<br/>]</pre> | no |
| <a name="input_nfs_hosts"></a> [nfs\_hosts](#input\_nfs\_hosts) | PVE node IPs allowed to mount lab NFS shares. Pass the live addresses at plan time; the default is a documentation range so this file stays free of lab addresses. | `list(string)` | <pre>[<br/>  "192.0.2.11",<br/>  "192.0.2.12",<br/>  "192.0.2.13",<br/>  "192.0.2.14"<br/>]</pre> | no |
| <a name="input_truenas_api_key"></a> [truenas\_api\_key](#input\_truenas\_api\_key) | TrueNAS API key. Prefer TRUENAS\_API\_KEY in the environment. Never commit this value. | `string` | `null` | no |
| <a name="input_truenas_endpoint"></a> [truenas\_endpoint](#input\_truenas\_endpoint) | TrueNAS WebSocket endpoint, for example wss://nas.example.internal/api/current. Empty uses a documentation placeholder so validate does not call the NAS. | `string` | `null` | no |
| <a name="input_truenas_insecure"></a> [truenas\_insecure](#input\_truenas\_insecure) | Skip TLS verify. Use only for a trusted-LAN self-signed NAS certificate. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_adopted"></a> [adopted](#output\_adopted) | Whether this stack is declaring live TrueNAS objects. |
| <a name="output_child_datasets"></a> [child\_datasets](#output\_child\_datasets) | Imported child dataset names on main\_data\_storage. |
| <a name="output_cloud_backup_task_id"></a> [cloud\_backup\_task\_id](#output\_cloud\_backup\_task\_id) | TrueNAS Cloud Backup task ids for config export and critical main\_data\_storage snapshots. Empty while cloud backup is disabled. |
| <a name="output_nfs_share_ids"></a> [nfs\_share\_ids](#output\_nfs\_share\_ids) | Imported NFS share IDs keyed by role. |
| <a name="output_pve_dataset"></a> [pve\_dataset](#output\_pve\_dataset) | Dedicated guest-disk dataset on main\_data\_storage. |
| <a name="output_pve_nfs_share_id"></a> [pve\_nfs\_share\_id](#output\_pve\_nfs\_share\_id) | NFS share ID for main\_data\_storage/pve. |
| <a name="output_unmanaged"></a> [unmanaged](#output\_unmanaged) | TrueNAS and PVE surfaces this stack deliberately does not own. |
| <a name="output_usb_datasets"></a> [usb\_datasets](#output\_usb\_datasets) | USB dataset names for ISO, CT templates, OCI images, and snapshot replicas. |
| <a name="output_usb_nfs_share_ids"></a> [usb\_nfs\_share\_ids](#output\_usb\_nfs\_share\_ids) | NFS share IDs for the USB CT template, OCI image, and ISO datasets. |
| <a name="output_usb_replication_task_ids"></a> [usb\_replication\_task\_ids](#output\_usb\_replication\_task\_ids) | Local snapshot replication task IDs onto usb\_snapshots. |
<!-- END_TF_DOCS -->

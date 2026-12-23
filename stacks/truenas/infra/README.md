# stacks/truenas/infra

Terraform adoption of live TrueNAS SCALE objects, maintained through GitHub
Atlantis. This stack imports child datasets, NFS shares, and scrub tasks, and
creates destination datasets on `usb_snapshots`. It does not create pools,
apps, or PVE NFS storage IDs.

Live pool roles after the 2026-12-22 recreate: `main_data_storage` is the
internal 1.8 TiB mirror and keeps HA NFS plus `k8s-csi`; `usb_snapshots` is
the USB 3.6 TiB mirror that will hold the ISO store, CT templates, OCI
images, and logs; `core-components` stays the apps pool. Pools remain data
sources. After that recreate the NFS share IDs are 5-8 and the scrub task IDs
are 1 (`core-components`), 3 (`main_data_storage`), and 4 (`usb_snapshots`).

This stack creates `usb_snapshots/iso`, `usb_snapshots/ct-templates`,
`usb_snapshots/oci-images`, and `usb_snapshots/logs`, plus local PUSH
replication tasks for the existing `ct-templates`, `oci-images`, and `logs`
datasets (`auto=false`; run them after apply). The live ISO library currently
shares `main_data_storage/ct-templates` with CT templates, so the ISO split
onto `usb_snapshots/iso` is a directory copy after that replica. NFS shares
6-8 stay on the source paths until a later cutover updates TrueNAS and the
PVE storage exports. Periodic snapshot tasks stay unmanaged.

Provider pin: `1.6.2`. Releases 1.7+ identify datasets by ZFS guid via
`pool.dataset.query` `extra.properties=["guid"]`. On TrueNAS 25.04.2.6 that
guid lookup fails with ENOENT after `pool.dataset.get_instance` succeeds, so
dataset import cannot complete. 1.6.2 reads and imports datasets by name.
Revisit the pin after a live import plan on 25.10 succeeds.

Atlantis plans this stack on a PR and applies after a human comments
`atlantis apply`. Live plan/apply needs `adopt=true` and the repository secret
`TRUENAS_API_KEY`. Endpoint and NFS allow-list come from optional
`TRUENAS_ENDPOINT` / `TRUENAS_NFS_NETWORKS`, otherwise from cluster-facts.
Review the PR plan before commenting apply.

```bash
# Offline validate (no NAS calls)
terraform init -backend=false
terraform validate

# Local live plan (CI/Atlantis is the apply path)
export TRUENAS_API_KEY=...   # never commit
terraform init -backend=false
terraform plan -var=adopt=true \
  -var=truenas_endpoint='wss://nas.example.internal/api/current' \
  -var='nfs_networks=["<LAN_CIDR>"]'
```

Pass the live NFS allow-list. The default is a documentation range and will show as drift against the NAS.

Leave `cluster-facts` TrueNAS host drift unresolved here: this stack takes the
endpoint from a variable, not from facts.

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
| [truenas_dataset.child](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_dataset.usb_child](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/dataset) | resource |
| [truenas_nfs_share.share](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/nfs_share) | resource |
| [truenas_replication_task.usb](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/replication_task) | resource |
| [truenas_scrub_task.pool](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/scrub_task) | resource |
| [truenas_dataset.main_root](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/dataset) | data source |
| [truenas_pool.core](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |
| [truenas_pool.main](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |
| [truenas_pool.usb](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_adopt"></a> [adopt](#input\_adopt) | When true, declare and import live TrueNAS datasets, NFS shares, and scrub tasks, and create usb\_snapshots datasets for iso, ct-templates, oci-images, and logs. Default false keeps validate/plan offline. | `bool` | `false` | no |
| <a name="input_nfs_networks"></a> [nfs\_networks](#input\_nfs\_networks) | NFS allow-list currently on the live shares. Pass the live CIDR at plan time; the default is a documentation range so this file stays free of lab addresses. | `list(string)` | <pre>[<br/>  "192.0.2.0/24"<br/>]</pre> | no |
| <a name="input_truenas_api_key"></a> [truenas\_api\_key](#input\_truenas\_api\_key) | TrueNAS API key. Prefer TRUENAS\_API\_KEY in the environment. Never commit this value. | `string` | `null` | no |
| <a name="input_truenas_endpoint"></a> [truenas\_endpoint](#input\_truenas\_endpoint) | TrueNAS WebSocket endpoint, for example wss://nas.example.internal/api/current. Empty uses a documentation placeholder so validate does not call the NAS. | `string` | `null` | no |
| <a name="input_truenas_insecure"></a> [truenas\_insecure](#input\_truenas\_insecure) | Skip TLS verify. Use only for a trusted-LAN self-signed NAS certificate. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_adopted"></a> [adopted](#output\_adopted) | Whether this stack is declaring live TrueNAS objects. |
| <a name="output_child_datasets"></a> [child\_datasets](#output\_child\_datasets) | Imported child dataset names on main\_data\_storage. |
| <a name="output_nfs_share_ids"></a> [nfs\_share\_ids](#output\_nfs\_share\_ids) | Imported NFS share IDs keyed by role. |
| <a name="output_unmanaged"></a> [unmanaged](#output\_unmanaged) | TrueNAS and PVE surfaces this stack deliberately does not own. |
| <a name="output_usb_datasets"></a> [usb\_datasets](#output\_usb\_datasets) | USB destination dataset names for ISO, CT templates, OCI images, and logs. |
<!-- END_TF_DOCS -->

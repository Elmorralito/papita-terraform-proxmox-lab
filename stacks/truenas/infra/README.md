# stacks/truenas/infra

Plan-only Terraform adoption of live TrueNAS SCALE objects. This stack imports
child datasets, NFS shares, and scrub tasks. It does not create pools, apps, or
PVE NFS storage IDs.

Provider pin: `1.6.2`. Releases 1.7+ identify datasets by ZFS guid via
`pool.dataset.query` `extra.properties=["guid"]`. On TrueNAS 25.04.2.6 that
guid lookup fails with ENOENT after `pool.dataset.get_instance` succeeds, so
dataset import cannot complete. 1.6.2 reads and imports datasets by name.
Revisit the pin after the NAS is on 25.10 or later.

Atlantis apply is disabled. A live plan needs `adopt=true`,
`TF_VAR_truenas_endpoint`, and `TRUENAS_API_KEY`. Do not apply until a human
reviews that plan and says yes.

```bash
# Offline validate (no NAS calls)
terraform init -backend=false
terraform validate

# Live plan only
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
| [truenas_nfs_share.share](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/nfs_share) | resource |
| [truenas_scrub_task.pool](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/resources/scrub_task) | resource |
| [truenas_dataset.main_root](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/dataset) | data source |
| [truenas_pool.core](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |
| [truenas_pool.main](https://registry.terraform.io/providers/truenas/truenas/1.6.2/docs/data-sources/pool) | data source |

## Inputs

| Name | Description | Type | Default | Required |
| ---- | ----------- | ---- | ------- | :------: |
| <a name="input_adopt"></a> [adopt](#input\_adopt) | When true, declare and import live TrueNAS datasets, NFS shares, and scrub tasks. Default false keeps validate/plan offline. | `bool` | `false` | no |
| <a name="input_nfs_networks"></a> [nfs\_networks](#input\_nfs\_networks) | NFS allow-list currently on the live shares. Pass the live CIDR at plan time; the default is a documentation range so this file stays free of lab addresses. | `list(string)` | <pre>[<br/>  "192.0.2.0/24"<br/>]</pre> | no |
| <a name="input_truenas_api_key"></a> [truenas\_api\_key](#input\_truenas\_api\_key) | TrueNAS API key. Prefer TRUENAS\_API\_KEY in the environment. Never commit this value. | `string` | `null` | no |
| <a name="input_truenas_endpoint"></a> [truenas\_endpoint](#input\_truenas\_endpoint) | TrueNAS WebSocket endpoint, for example wss://nas.example.internal/api/current. Empty uses a documentation placeholder so validate does not call the NAS. | `string` | `null` | no |
| <a name="input_truenas_insecure"></a> [truenas\_insecure](#input\_truenas\_insecure) | Skip TLS verify. Use only for a trusted-LAN self-signed NAS certificate. | `bool` | `true` | no |

## Outputs

| Name | Description |
| ---- | ----------- |
| <a name="output_adopted"></a> [adopted](#output\_adopted) | Whether this stack is declaring live TrueNAS objects. |
| <a name="output_child_datasets"></a> [child\_datasets](#output\_child\_datasets) | Imported child dataset names. |
| <a name="output_nfs_share_ids"></a> [nfs\_share\_ids](#output\_nfs\_share\_ids) | Imported NFS share IDs keyed by role. |
| <a name="output_unmanaged"></a> [unmanaged](#output\_unmanaged) | TrueNAS and PVE surfaces this stack deliberately does not own. |
<!-- END_TF_DOCS -->

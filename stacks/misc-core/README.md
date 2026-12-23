# misc-core spoke — HA PostgreSQL OCI CT on lab LAN

| Path | Role |
|------|------|
| `.papita/iac.yaml` | WorkloadRequest (`oci_lxc_guest`) |
| `infra/` | Thin Terraform root → `modules/misc-core` |
| `infra/spoke_contract.fixture.json` | Offline hub contract for CI |

## Specs

| Item | Value |
|------|--------|
| VMID | 230 |
| CPU / RAM | 2 / 4 GiB |
| Rootfs / data vol | 16 GiB / 128 GiB on `ha_disk_storage` (`truenas-nfs-main`); mount `/var/lib/postgresql` |
| OCI datastore | `storage_ids.media` (`truenas-nfs-media`) |
| Image | `docker.io/library/postgres:18` (pinned) |
| HA | node-affinity rule (`ha_nodes`, PVE 9+) |
| LAN IP (default) | `172.16.20.10/16` via `vmbr0` |
| Credentials | random → TF state + CT env; OCI create uses post-create env PUT then HA start (bpg#2789) |
| Egress | NIC FW flag on; **WAN deny except updates** → pfSense / edge FW |

## CI (hub)

Generic stack CI (see `docs/CI.md` / `connectors/stacks.registry.yaml`):

| Event | Action |
|-------|--------|
| PR → main (misc-core paths) | validate + fixture plan + live plan |
| Push to main (same paths) | validate / plan / policy / atlantis-plan only (no auto-apply) |
| Deploy                    | PR comment \`terraformer apply\` (alias \`atlantis apply\`) — [docs/ATLANTIS.md](../../docs/ATLANTIS.md) |

Secrets (repo): `AWS_TF_STATE_ACCESS_KEY_ID`, `AWS_TF_STATE_SECRET_ACCESS_KEY`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_ENDPOINT`. Client registry: `connectors/clients.registry.yaml` → `misc-core` (`oci_self_pull: true`).

## Commands

```bash
# Fixture stub plan (no Proxmox create):
make misc-core-plan

# Or manually:
cd stacks/misc-core/infra
terraform init -backend=false
terraform plan -var='use_fixture=true' -var='use_remote_state=false'

# Live plan/apply is CI-owned; operator override:
gh workflow run dispatch-apply.yml -R Elmorralito/papita-terraform-proxmox-lab \
  -f client_id=misc-core -f command=plan
```

## Credentials & rotation

```bash
terraform output -json postgres_credentials   # sensitive
terraform output credentials_rotation
# Rotate: -var='credential_rotation_epoch=N' then ALTER ROLE if PGDATA already initialized.
```

## After apply

Official image initializes Postgres on first start when PGDATA is empty. Bind stays LAN-only; do not publish 5432 on WAN.

**Replace risk:** applying over the old Debian LXC at VMID 230 destroys/recreates the guest. Snapshot or destroy the old CT first.

## Egress policy (outside this repo)

On pfSense (VMID 100), for source `172.16.20.10`:

- Allow LAN ↔ LAN as needed
- Allow DNS/NTP to lab resolvers
- Allow HTTPS to Docker Hub / OCI registries **only during image pull** (or pre-pull offline)
- Deny all other WAN egress

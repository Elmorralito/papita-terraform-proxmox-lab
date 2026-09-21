# misc-core spoke — HA PostgreSQL LXC on lab LAN

| Path | Role |
|------|------|
| `.papita/iac.yaml` | WorkloadRequest (`lxc_guest`) |
| `infra/` | Thin Terraform root → `modules/misc-core` |
| `infra/spoke_contract.fixture.json` | Offline hub contract for CI |

## Specs

| Item | Value |
|------|--------|
| VMID | 230 |
| CPU / RAM / disk | 2 / 4 GiB / 128 GiB |
| Storage | `ha_disk_storage` (`truenas-nfs-main`) |
| HA group | `papita-ha` |
| LAN IP (default) | `172.16.20.10/16` via `vmbr0` |
| OStemplate | `truenas-nfs-media:vztmpl/debian-13-standard_13.6-1_amd64.tar.zst` |
| Egress | NIC FW flag on; **WAN deny except updates** → pfSense / edge FW |

## CI (hub)

| Event | Job | Action |
|-------|-----|--------|
| PR → main | `plan-misc-core-live` | Live plan vs MinIO/Proxmox (no apply) |
| Push to main (misc-core paths) | `apply-misc-core` | Apply after successful live plan |

Secrets (repo): `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_ENDPOINT`. Registry: `connectors/clients.registry.yaml` → `misc-core`.

## Commands

```bash
# Fixture stub plan (no Proxmox create):
make misc-core-plan

# Or manually:
cd examples/misc-core/infra
terraform init -backend=false
terraform plan -var='use_fixture=true' -var='use_remote_state=false'

# Live plan/apply is CI-owned; operator override:
gh workflow run dispatch-apply.yml -R Elmorralito/papita-terraform-proxmox-lab \
  -f client_id=misc-core -f command=plan
```

## After apply — PostgreSQL

Terraform does not install Postgres. On the CT:

1. `apt update && apt install -y postgresql`
2. Bind to LAN IP only; `pg_hba.conf` allow `172.16.0.0/16`
3. Do not publish 5432 on WAN

## Egress policy (outside this repo)

On pfSense (VMID 100), for source `172.16.20.10`:

- Allow LAN ↔ LAN as needed
- Allow DNS/NTP to lab resolvers
- Allow HTTPS (and HTTP if required) **only** to Debian/security mirror destinations (or a lab apt cache)
- Deny all other WAN egress

`modules/lxc-guest` only sets `firewall = true` on the CT NIC.

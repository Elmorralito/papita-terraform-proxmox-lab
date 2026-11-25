# piggies-reporting spoke — Debian 13 QEMU VM for Apache Superset BI

| Path | Role |
|------|------|
| `.papita/iac.yaml` | WorkloadRequest (`qemu_guest`, VMID 235, dynamic 6–12 GiB RAM) |
| `infra/` | Thin Terraform root -> `modules/piggies-reporting` |
| `addons/` | Docker Compose + `superset_config.py` + declarative YAML dashboards bundle |
| `infra/spoke_contract.fixture.json` | Offline hub contract for CI |

## Specs

| Item | Value |
|------|-------|
| VMID | `235` |
| Preferred Node | `pve-003` (16 cores, 18.47 GiB live free RAM); HA failover to `pve-001`, `pve-004` |
| vCPU / Disk | 4 cores (`x86-64-v2-AES`) / 40 GiB on `truenas-nfs-main` |
| Dynamic Memory (`virtio_balloon`) | `6144 MiB` (6 GiB guaranteed baseline floor) to `12288 MiB` (12 GiB scale-out ceiling) |
| Base Template | Full clone of VMID `9000` (`debian-13-genericcloud` on `pve-001`) |
| LAN IP | `172.16.20.12/16` via `vmbr0` (gateway `172.16.0.1`) |
| Port | Apache Superset **6.0** on `8088` (subpath `/bi`; needs ≥6.0 for `SUPERSET_APP_ROOT`) |
| Databases | Metadata DB: `172.16.20.10:5432/superset_meta` · Analytics Views: `172.16.20.10:5432/piggies` (`piggies_bi_ro` on `v_bi_*`) |

## Provision VM 235 (Proxmox)

Atlantis `papita-spoke-live` apply already passes `-var=manage=true`. The spoke now also
reads `TF_VAR_ssh_public_key_file` (via `papita_export_lab_ssh`) so cloud-init installs
`debian`’s authorized key — without that, apply would create an unreachable guest.

1. Open a PR that touches `stacks/piggies-reporting/**/*.tf` or `modules/piggies-reporting/**/*.tf`.
2. Wait for `terraform-gate`, then comment `atlantis apply` (see `docs/ATLANTIS.md`).
3. Confirm guest: Proxmox VMID **235** / `piggies-reporting` on **pve-003**, ping `172.16.20.12`.

Local apply (self-hosted runner or workstation with Proxmox API creds):

```bash
cd stacks/piggies-reporting/infra
export TF_VAR_manage=true
export TF_VAR_use_fixture=false TF_VAR_use_remote_state=true
export TF_VAR_ssh_public_key_file="${HOME}/.ssh/id_ed25519.pub"
# plus PROXMOX_VE_* / TF_VAR_proxmox_* as usual
terraform apply
```

## Bring-up checklist (embed into Piggies)

1. Alembic `0104` on `piggies`, then `addons/scripts/provision_piggies_bi_ro.sh` (LOGIN + password).
2. Copy `addons/.env.example` → `/opt/piggies-reporting/.env` on VM 235; sync guest JWT:

   ```bash
   ./addons/scripts/sync_guest_jwt_env.sh
   # SUPERSET_GUEST_TOKEN_JWT_SECRET must match K8s piggies-reporting-bi / SUPERSET_GUEST_TOKEN_SECRET
   ```

3. Export dashboards to `addons/superset/assets/piggies_dashboards_bundle.zip` (see `addons/superset/assets/ASSETS.md`); `docker compose up` imports on init.
4. Lockstep UUIDs: `python3 addons/scripts/check_dashboard_uuids.py <path-to-insights_superset_embed.py>`.
5. Flip Piggies Helm lab `reportingBi.enabled: true` (kept soft-off until this VM is up) + Ingress `/bi` → this VM.

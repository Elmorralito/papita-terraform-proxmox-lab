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
| Port | Apache Superset `8088` (subpath `/bi`) |
| Databases | Metadata DB: `172.16.20.10:5432/superset_meta` · Analytics Views: `172.16.20.10:5432/piggies` (`piggies_bi_ro` on `v_bi_*`) |

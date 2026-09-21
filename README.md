# papita-terraform-proxmox-lab

Declarative **infrastructure backbone** for Proxmox cluster `pvecm-oldtimers`. Other Papita projects consume remote-state outputs; node bootstrap and HA/NFS attach stay in [`papita-proxmox-lab`](https://github.com/Elmorralito/papita-proxmox-lab).

## Layout

| Path                              | Role                                         |
| --------------------------------- | -------------------------------------------- |
| `modules/cluster-facts`           | ARCHITECTURE-encoded facts (no resources)    |
| `envs/lab`                        | Lab root: provider pin, state, spoke outputs |
| `examples/consumer-app`           | Spoke reading `spoke_contract`               |
| `docs/INTEGRATION.md`             | Contracts + MCP reconcile                    |
| `docs/STATE.md`                   | Local → S3/MinIO migration                   |
| `.github/workflows/terraform.yml` | fmt / validate / plan                        |

## Quick start

```bash
make fmt validate plan apply
make consumer-plan
```

MVP manages **no guests** (pfSense 100 / Fedora 101 are inventory-only). Commit **`envs/lab/.terraform.lock.hcl`**.

## Facts source

Encoded from `papita-proxmox-lab/docs/ARCHITECTURE.md` (snapshot **2026-09-19**). Re-confirm with proxmox-ve + truenas MCP after Tailscale/`mcp.json` restore, then set `live_reconciled=true`.

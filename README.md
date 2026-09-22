# papita-terraform-proxmox-lab

Declarative **infrastructure backbone** for Proxmox cluster `pvecm-oldtimers`. Other Papita projects consume remote-state outputs; node bootstrap and HA/NFS attach stay in [`papita-proxmox-lab`](https://github.com/Elmorralito/papita-proxmox-lab).

## Layout

| Path                               | Role                                       |
| ---------------------------------- | ------------------------------------------ |
| `modules/cluster-facts`            | ARCHITECTURE-encoded facts                 |
| `modules/qemu-guest` / `lxc-guest` | Guest modules                              |
| `modules/misc-core`                | PostgreSQL OCI composed module             |
| `stacks/misc-core`                 | In-hub misc-core Terraform root + manifest |
| `envs/lab`                         | Hub root + MinIO remote state              |
| `connectors/`                      | Schema, client registry, stacks registry   |
| `docs/INTEGRATION.md`              | Spoke contract + onboarding                |
| `docs/STATE.md`                    | MinIO state                                |
| `docs/RUNNER.md`                   | Self-hosted `papita-lab` runner            |
| `docs/ARCHITECTURE-INTEGRATOR.md`  | Integrator design                          |
| `docs/ROADMAP-INTEGRATOR.md`       | Phased plan                                |
| `docs/CI.md`                       | Stack-based validate / plan / apply        |
| `.github/workflows/`               | Hub CI + reusable-iac + smoke              |

## Quick start

```bash
make fmt validate plan
make schema-check misc-core-plan
make stacks-resolve
```

Secrets for MinIO: `source .secrets/minio-tf.env` (gitignored). Runner: [docs/RUNNER.md](docs/RUNNER.md).

MVP does **not** recreate guests 100/101. Live guest create needs `manage=true` and a valid Proxmox API token.

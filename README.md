# papita-terraform-proxmox-lab

Declarative **infrastructure backbone** for Proxmox cluster `pvecm-oldtimers`. Other Papita projects consume remote-state outputs; node bootstrap and HA/NFS attach stay in [`papita-proxmox-lab`](https://github.com/Elmorralito/papita-proxmox-lab).

## Layout

| Path                              | Role                                         |
| --------------------------------- | -------------------------------------------- |
| `modules/cluster-facts`           | ARCHITECTURE-encoded facts                   |
| `modules/qemu-guest`              | Guest module (`manage=true` clones template) |
| `envs/lab`                        | Hub root + MinIO remote state                |
| `connectors/`                     | `.papita` schema + client caller template    |
| `examples/consumer-app`           | Sample client (fixture plan)                 |
| `examples/client-save-ma-money`   | Pilot scaffold                               |
| `docs/INTEGRATION.md`             | Spoke contract + onboarding                  |
| `docs/STATE.md`                   | MinIO state                                  |
| `docs/RUNNER.md`                  | Self-hosted `papita-lab` runner              |
| `docs/ARCHITECTURE-INTEGRATOR.md` | Integrator design                            |
| `docs/ROADMAP-INTEGRATOR.md`      | Phased plan                                  |
| `docs/CI.md`                      | PR plan gate vs future apply-on-main         |
| `.github/workflows/`              | Hub CI + reusable-iac + smoke                |

## Quick start

```bash
make fmt validate plan
make schema-check consumer-plan smm-plan
```

Secrets for MinIO: `source .secrets/minio-tf.env` (gitignored). Runner: [docs/RUNNER.md](docs/RUNNER.md).

MVP does **not** recreate guests 100/101. Live VM create needs `manage=true`, `clone_vmid`, and a valid Proxmox API token.

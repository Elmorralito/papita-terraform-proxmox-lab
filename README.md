# papita-terraform-proxmox-lab

Declarative **infrastructure backbone** for Proxmox cluster `pvecm-oldtimers`. Other Papita projects consume remote-state outputs; node bootstrap and HA/NFS attach stay in [`papita-proxmox-lab`](https://github.com/Elmorralito/papita-proxmox-lab).

## Layout

| Path                               | Role                                                          |
| ---------------------------------- | ------------------------------------------------------------- |
| `modules/cluster-facts`            | ARCHITECTURE-encoded facts                                    |
| `modules/qemu-guest` / `lxc-guest` | Guest modules                                                 |
| `modules/misc-core`                | PostgreSQL OCI composed module                                |
| `modules/k8s-monitor`              | Debian LXC for external Prometheus/Grafana/Alertmanager       |
| `modules/k8s-*`                    | K8s HA LB / control-plane / worker pool                       |
| `stacks/misc-core`                 | In-hub misc-core Terraform root + manifest                    |
| `stacks/k8s-monitor`               | In-hub monitoring LXC + Compose addons                        |
| `stacks/k8s-ha`                    | K8s HA live stack (Terraformer spoke; `manage=false` default) |
| `envs/lab`                         | Hub root + AWS S3 remote state                                |
| `connectors/`                      | Schema, client registry, stacks registry                      |
| `docs/INTEGRATION.md`              | Spoke contract + onboarding                                   |
| `docs/K8S-HA.md`                   | K8s HA topology, blockers, bootstrap                          |
| `docs/K8S-BOOTSTRAP.md`            | kubeadm VIP → init → join → CNI runbook                       |
| `docs/STATE.md`                    | AWS S3 state                                                  |
| `docs/RUNNER.md`                   | Self-hosted `papita-lab` runner                               |
| `docs/ARCHITECTURE-INTEGRATOR.md`  | Integrator design                                             |
| `docs/ROADMAP-INTEGRATOR.md`       | Phased plan                                                   |
| `docs/CI.md`                       | Stack-based validate / plan / apply                           |
| `.github/workflows/`               | Hub CI + reusable-iac + smoke                                 |

## Quick start

```bash
make fmt validate plan
make schema-check misc-core-plan k8s-ha-plan k8s-monitor-plan
make stacks-resolve
```

State is in AWS S3. Local plans use `AWS_PROFILE`; CI uses GitHub Actions secrets `AWS_TF_STATE_ACCESS_KEY_ID` and `AWS_TF_STATE_SECRET_ACCESS_KEY`. See [docs/STATE.md](docs/STATE.md). Runner: [docs/RUNNER.md](docs/RUNNER.md).

MVP does **not** recreate guests 100/101. Live guest create needs `manage=true` and a valid Proxmox API token.

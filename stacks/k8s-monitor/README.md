# k8s-monitor spoke — Debian LXC for Prometheus + Grafana + Alertmanager

| Path | Role |
|------|------|
| `.papita/iac.yaml` | WorkloadRequest (`lxc_guest`) |
| `infra/` | Thin Terraform root → `modules/k8s-monitor` |
| `addons/` | Docker Compose + Prometheus/Alertmanager configs + K8s scrape RBAC |
| `infra/spoke_contract.fixture.json` | Offline hub contract for CI |

## Specs

| Item | Value |
|------|--------|
| VMID | 231 |
| CPU / RAM / disk | 4 / 8 GiB / 64 GiB on `ha_disk_storage` (`truenas-nfs-main`) |
| Template | Debian 13 vztmpl on `truenas-nfs-media` (registry `ostemplate`) |
| Features | nesting (Docker-in-LXC); unprivileged |
| HA | node-affinity rule (`ha_nodes`, PVE 9+) |
| LAN IP (default) | `172.16.20.11/16` via `vmbr0` |
| Ports (LAN) | Prometheus `9090`, Alertmanager `9093` on CT; Grafana `3000` on QDevice `172.16.0.99` |
| Egress | NIC FW flag on; **WAN deny except updates / image pulls** → pfSense |

## CI (hub)

| Event | Action |
|-------|--------|
| PR → main (k8s-monitor paths) | validate + fixture plan + live plan |
| Push to main (same paths) | validate / plan / policy / atlantis-plan only (no auto-apply) |
| Deploy | PR comment \`terraformer apply\` (alias \`atlantis apply\`) — [docs/ATLANTIS.md](../../docs/ATLANTIS.md) |

Client registry: `connectors/clients.registry.yaml` → `k8s-monitor` (`guest_kind: lxc` + `ostemplate`).

## Commands

```bash
make k8s-monitor-plan

# Or manually:
cd stacks/k8s-monitor/infra
terraform init -backend=false
terraform plan -var='use_fixture=true' -var='use_remote_state=false'
```

## After apply (bootstrap)

Terraform only creates the Debian CT. Then follow **[addons/k8s/README.md](addons/k8s/README.md)**:

1. Install Docker + Compose on the CT
2. Copy `addons/` onto the CT under `/opt/k8s-monitor`
3. Apply in-cluster scrape RBAC + exporters
4. Place SA token at `/opt/k8s-monitor/secrets/k8s-bearer.token`
5. `docker compose up -d`

Grafana: `http://172.16.0.99:3000` on the QDevice Pi (not on CT 231; LAN-only).

## Egress policy (outside this repo)

On pfSense (VMID 100), for source `172.16.20.11`:

- Allow LAN ↔ LAN (especially `172.16.30.10:6443` and node kubelets)
- Allow DNS/NTP to lab resolvers
- Allow HTTPS to Docker Hub / registries **only during image pull**
- Deny all other WAN egress

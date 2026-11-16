# Orchestrator addon (`hatchet-lite`) — issue #88

Shared control plane for lab apps on `k8s-ha`. **Initial consumer:** `Piggies-VetPharma-Track` (#171–#175). Engine DEC: `Elmorralito/Piggies-VetPharma-Track#171` (Hatchet Lite primary).

Design detail: [`docs/research/orchestrator-implementation-strategy-issue-88.md`](../../../../docs/research/orchestrator-implementation-strategy-issue-88.md).

## Topology

| Piece | Where |
|-------|--------|
| Control plane | `orchestrator` namespace — this addon |
| Workers | App namespaces (`piggies-vetpharma`, `piggies-vetpharma-preprod`) — outbound gRPC |
| Metadata DB | `misc-core` `172.16.20.10` database `hatchet` (`TZ=UTC`) |
| UI | `https://orchestrator.lab.papita` via ingress-nginx only (not public Envoy) |
| Metrics | `:9090/metrics` via `k8s-monitor` API-proxy |

See [CUTOVER.md](./CUTOVER.md) for live progress.

## Prerequisites (do not skip)

1. Run disposable PG18 smoke: `./scripts/pg18-smoke.sh`
2. Confirm `misc-core` `max_connections >= 200`
3. Apply `sql/01-create-hatchet-db.sql` (replace `CHANGE_ME`)
4. Create the live Secret from `secret.example.yaml` (never commit real values)

## Apply

```bash
kubectl apply -f namespace.yaml
# create Secret hatchet-lite in orchestrator (see secret.example.yaml)
kubectl apply -f services.yaml
kubectl apply -f hatchet-lite-deployment.yaml
kubectl apply -f ingress.yaml
```

Merge CoreDNS hosts from `../helm-deploy/coredns-piggies-hosts.yaml` (`orchestrator.lab.papita` → `172.16.30.50`), then:

```bash
kubectl -n kube-system rollout restart deploy/coredns
```

Reload Prometheus on `k8s-monitor` after `stacks/k8s-monitor/addons/prometheus/prometheus.yml` gains the `hatchet-lite` job.

## Consumer cutover notes

- Workers need `HATCHET_CLIENT_TOKEN` (per-environment Hatchet tenant) and
  `HATCHET_CLIENT_HOST_PORT=hatchet-lite-grpc.orchestrator.svc.cluster.local:7070`
- No extra `batch/jobs` RBAC required for Hatchet workers (`rbac-piggies.yaml` unchanged)
- Retire legacy `worker-receipt-extract` / `worker-scans` / `outbox` / `projector` only after preprod flows are green

## Rollback

Scale `hatchet-lite` to 0 and re-enable legacy app worker Deployments. Hatchet metadata DB does not own Piggies domain tables.

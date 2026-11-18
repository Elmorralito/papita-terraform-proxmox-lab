# Orchestrator addon (`hatchet-lite`) — issue #88

Shared control plane for lab apps on `k8s-ha`. **Architecture (canonical):** [`docs/ORCHESTRATOR.md`](../../../../docs/ORCHESTRATOR.md).

**Initial consumer:** `Piggies-VetPharma-Track` (#171–#175). Engine DEC: that repo’s `#171` (Hatchet Lite primary). Task/DAG definitions stay in the consumer repo; this addon is hub-only.

Research (historical): [`docs/research/orchestrator-implementation-strategy-issue-88.md`](../../../../docs/research/orchestrator-implementation-strategy-issue-88.md).

Live progress: [CUTOVER.md](./CUTOVER.md).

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
kubectl apply -f hatchet-lite-pvc.yaml   # persist /config (JWT keys); never emptyDir
kubectl apply -f hatchet-lite-deployment.yaml
kubectl apply -f ingress.yaml
```

**Critical:** `/config` must be a PVC (`hatchet-lite-config`). An `emptyDir` regenerates
encryption/JWT keys on every pod restart and turns every `HATCHET_CLIENT_TOKEN` into
`invalid auth token` (workers CrashLoop).

**Tenants (one per consumer env):**

```bash
./scripts/create-tenant.sh piggies-preprod piggies-preprod development
./scripts/create-tenant.sh piggies-prod piggies-prod production
./scripts/mint-tenant-token.sh piggies-preprod piggies-preprod piggies-vetpharma-preprod piggies-hatchet
./scripts/mint-tenant-token.sh piggies-prod piggies-prod piggies-vetpharma piggies-hatchet
```

**Do not use the Hatchet `default` tenant for app workflows.** UI “Run” on
`default` with an empty payload produced the historical `receipt-extract`
`FAILED` rows (`REQUEUED_NO_WORKER` / Pydantic missing `tenant_id`). Always
trigger under `piggies-preprod` / `piggies-prod` tokens (or the API enqueue path).
After cutover, run `./scripts/disable-default-tenant-crons.sh` so leftover
Default `*/15` outbox/projector (and scans) stop enqueueing against empty workers.

Remint after any intentional `/config` key rotation. UI is HTTPS:
`https://orchestrator.lab.papita` (Secret `hatchet-lite-tls`).

**Pool sizing:** `DATABASE_MAX_CONNS=80` (Lite). Leave headroom on misc-core
(`max_connections=200`). If `acquired_connections` pegs the pool or you see
`SQLSTATE 57014` / worker heartbeat `DEADLINE_EXCEEDED`, calm sub-minute crons
before raising the pool further.

**Critical (clocks):** Lite stamps `Worker.lastHeartbeatAt` with engine `time.Now()`,
but assign eligibility uses Postgres `NOW()` with a **5s** window. If misc-core PG
(or the PVE host clock the LXC follows) drifts **>5s ahead of k8s workers**, every
task stays `QUEUED` forever (`hatchet_assigned_tasks=0`, `REQUEUED_NO_WORKER`). Keep
PVE + CT 230 within ~1s of k8s NTP (`chronyc sources` / `date -u` skew check).

Merge CoreDNS hosts from `../helm-deploy/coredns-piggies-hosts.yaml` (`orchestrator.lab.papita` → `172.16.30.50`), then:

```bash
kubectl -n kube-system rollout restart deploy/coredns
```

Reload Prometheus on `k8s-monitor` after `stacks/k8s-monitor/addons/prometheus/prometheus.yml` gains the `hatchet-lite` job, and sync `rules/orchestrator.yml` (failed-task / assign-latency / Lite-down alerts).

**Acceptance:** `./scripts/acceptance-check.sh` (pool=80, crons `*/60`, workers Ready,
requires a recent piggies `receipt-extract` COMPLETED, fails stale QUEUED/RUNNING >15m).

**Consumer safety nets (Piggies):** outbox/projector use `CANCEL_NEWEST` at `*/60`;
heavy worker registers `receipt-extract-reconcile` (`*/5`) to drain stranded `pending`.

## Consumer cutover notes

- Workers need `HATCHET_CLIENT_TOKEN` (per-environment Hatchet tenant) and
  `HATCHET_CLIENT_HOST_PORT=hatchet-lite-grpc.orchestrator.svc.cluster.local:7070`
- No extra `batch/jobs` RBAC required for Hatchet workers (`rbac-piggies.yaml` unchanged)
- Retire legacy `worker-receipt-extract` / `worker-scans` / `outbox` / `projector` only after preprod flows are green
- Full topology, sizing, and multi-app onboarding: [`docs/ORCHESTRATOR.md`](../../../../docs/ORCHESTRATOR.md)

## Rollback

Scale `hatchet-lite` to 0 and re-enable legacy app worker Deployments. Hatchet metadata DB does not own app domain tables.

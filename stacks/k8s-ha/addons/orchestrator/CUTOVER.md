# Orchestrator cutover checklist (#88)

## Completed

- [x] Engine DEC on `Elmorralito/Piggies-VetPharma-Track#171` (Hatchet Lite primary)
- [x] Research merged (`#96` → `main`)
- [x] Addon manifests in-tree (`stacks/k8s-ha/addons/orchestrator/`)
- [x] **PG18 smoke** — `./scripts/pg18-smoke.sh` succeeded locally (2026-11-16):
      `hatchet-lite:v0.114.2` ready against `postgres:18` (UTC)
- [x] Namespace / Services / Ingress applied on `k8s-ha` (control-plane objects only)

## Blocked / operator-owned

- [x] Create dedicated `hatchet` role + DB on `misc-core` (`172.16.20.10`) via `sql/01-create-hatchet-db.sql`
- [x] `max_connections = 200` effective after misc-core CT reboot (2026-11-16)
- [x] Create Secret `orchestrator/hatchet-lite` (rotated after provision; not committed)
- [x] `kubectl apply -f hatchet-lite-deployment.yaml` — Running `1/1`
- [x] Persist `/config` via PVC `hatchet-lite-config` (nfs-csi) — **required**; emptyDir
      rotates JWT keys and invalidates `HATCHET_CLIENT_TOKEN` on every restart
- [x] Merge CoreDNS hosts stanza into live Corefile and restart `coredns` (`orchestrator.lab.papita` → `172.16.30.50`)
- [x] Reload Prometheus on `k8s-monitor` with the `hatchet-lite` scrape job (target **up**; `SERVER_PROMETHEUS_ENABLED`)
- [x] Mint Hatchet API tokens (default tenant) → Secrets `piggies-hatchet` in preprod/prod namespaces (rotated)
- [x] Enable Piggies Helm `orchestrator.heavy` + `receiptExtractEnabled` on **preprod** (dual-run with legacy receiptExtract; `#171`/`#182` merged)
- [x] Enable Piggies Helm `orchestrator.realtime` on **preprod** for `#173`/`#174` (dual-run; `#184`/`#187`)
- [x] Remint tokens after PVC cutover; confirm workers assign (no `SCHEDULING_TIMED_OUT` flood)
      — 2026-11-17: clock skew (PG vs k8s) was the assign blocker; after NTP align + Lite
      sizing, `hatchet_assigned_tasks`/`succeeded` climb; Piggies #189 closed
- [ ] Retire legacy `worker-scans` / `worker-outbox` / `worker-projector` / `worker-receipt-extract` after soak
- [ ] Prod tokens + worker cutover
- [ ] Piggies #175 Insights export/import → orchestrator-heavy (next app step)

Canonical architecture: [`docs/ORCHESTRATOR.md`](../../../../docs/ORCHESTRATOR.md).

## Rollback

Delete Ingress/Services/Namespace when unused, or scale Deployment to 0 after it exists.
Domain data stays in the `piggies` DB; Hatchet metadata is isolated in `hatchet`.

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
- [x] Mint Hatchet API tokens → Secrets `piggies-hatchet` in preprod/prod namespaces (rotated)
- [x] **Per-env Hatchet tenants:** `piggies-preprod` + `piggies-prod` (scripts:
      `scripts/create-tenant.sh`, `scripts/mint-tenant-token.sh`)
- [x] Enable Piggies Helm `orchestrator.heavy` + `receiptExtractEnabled` on **preprod** (`#171`/`#182`)
- [x] Enable Piggies Helm `orchestrator.realtime` on **preprod** for `#173`/`#174` (`#184`/`#187`)
- [x] Remint tokens after PVC cutover; confirm workers assign (no `SCHEDULING_TIMED_OUT` flood)
      — 2026-11-17: clock skew (PG vs k8s) was the assign blocker; after NTP align + Lite
      sizing, `hatchet_assigned_tasks`/`succeeded` climb; Piggies #189 closed
- [x] TLS on `orchestrator.lab.papita` (Ingress `hatchet-lite-tls` self-signed; `SERVER_URL=https://…`,
      `SERVER_AUTH_COOKIE_INSECURE=f`)
- [x] Retire legacy `worker-scans` / `worker-outbox` / `worker-projector` / `worker-receipt-extract`
      on **preprod** (Helm rev 55; only `worker-heavy` + `worker-realtime` remain)
- [ ] **Prod Helm cutover** — values ready in Piggies `values.public.yaml`; live release stuck/failed
      during API VIP blips (`pending-upgrade` / failed rev 31–32). Recover with
      `helm rollback piggies-vetpharma 30 -n piggies-vetpharma` then re-upgrade, or hub
      `dispatch-helm-deploy` once API is stable. Token Secret already patched for `piggies-prod`.
- [x] Hub flag for Insights (#175): `orchestrator.insightsJobsEnabled=true` in preprod/public values
      (app workflow completeness still owned by Piggies #175)
- [x] Pool + cron calm (2026-11-17/18): `DATABASE_MAX_CONNS=80`; outbox/projector
      `*/60` (was `*/15`→`*/30`; still multi-second flushes + statement timeouts under
      dual-env load). Reconcile `*/5`.
- [x] Default-tenant hygiene (2026-11-18): disable zombie `*/15` outbox/projector
      (+ scans) on `default`, pause Default workflows with DROP queue behavior —
      `./scripts/disable-default-tenant-crons.sh`. Do not re-register workers against Default.
- [ ] Prometheus alert rules: `stacks/k8s-monitor/addons/prometheus/rules/orchestrator.yml`
      — sync onto k8s-monitor Prometheus `rules/` + `/-/reload` + confirm rules active
      (also mirrored for `papita-sync-k8s-monitor.sh`; needs pct on the CT host)
- [x] Acceptance script: `./scripts/acceptance-check.sh` (stricter: requires COMPLETED
      piggies extract, fails stale QUEUED/RUNNING >15m, both cron envs, both heavy HB)

Canonical architecture: [`docs/ORCHESTRATOR.md`](../../../../docs/ORCHESTRATOR.md).

## Rollback

Delete Ingress/Services/Namespace when unused, or scale Deployment to 0 after it exists.
Domain data stays in the `piggies` DB; Hatchet metadata is isolated in `hatchet`.

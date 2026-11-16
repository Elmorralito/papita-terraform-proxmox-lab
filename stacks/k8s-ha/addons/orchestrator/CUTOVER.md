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
- [~] `ALTER SYSTEM SET max_connections = 200` applied; **Postgres restart still required** for it to take effect (currently effective value remains 100)
- [x] Create Secret `orchestrator/hatchet-lite` (rotated after provision; not committed)
- [x] `kubectl apply -f hatchet-lite-deployment.yaml` — Running `1/1`
- [ ] Merge CoreDNS hosts stanza into live Corefile (or rewrite) and restart `coredns`
- [ ] Reload Prometheus on `k8s-monitor` with the `hatchet-lite` scrape job
- [ ] Mint Hatchet tenant tokens for `piggies-vetpharma-preprod` / `piggies-vetpharma`
- [ ] Enable Piggies Helm `orchestrator.heavy` + `receiptExtractEnabled` (PR `#182` / issue `#171`)

## Rollback

Delete Ingress/Services/Namespace when unused, or scale Deployment to 0 after it exists.
Domain data stays in the `piggies` DB; Hatchet metadata is isolated in `hatchet`.

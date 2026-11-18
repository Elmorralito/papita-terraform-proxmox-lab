# Shared lab orchestrator (Hatchet Lite)

**Canonical** setup and architecture for the `k8s-ha` orchestrator control plane.

|                           |                                                                                                                                                                                             |
| ------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Engine**                | Hatchet Lite `v0.114.2` (Postgres task queue; no RabbitMQ)                                                                                                                                  |
| **Addon**                 | [`stacks/k8s-ha/addons/orchestrator/`](../stacks/k8s-ha/addons/orchestrator/)                                                                                                               |
| **Issue**                 | [#88](https://github.com/Elmorralito/papita-terraform-proxmox-lab/issues/88)                                                                                                                |
| **Live cutover**          | [`CUTOVER.md`](../stacks/k8s-ha/addons/orchestrator/CUTOVER.md)                                                                                                                             |
| **Research (historical)** | [`docs/research/orchestrator-implementation-strategy-issue-88.md`](./research/orchestrator-implementation-strategy-issue-88.md), [benchmark](./research/orchestrator-benchmark-issue-88.md) |

Consumer apps own **task/workflow definitions and worker images** only. Example: Piggies task catalog lives in that app repo; this document owns hub topology, sizing, DNS, DB, observability, and multi-app onboarding.

---

## Topology

```text
LAN / Tailscale ──► ingress-nginx (172.16.30.50) ──► orchestrator.lab.papita (:8888 UI/REST)
                                                              │
k8s-monitor (CT 231)                                          ▼
  └─ API VIP services/proxy ──► orchestrator/hatchet-lite (:9090/metrics)
                                                              ▲
app namespaces (piggies-*, future apps)                       │ gRPC :7070 ClusterIP
  ├─ API (optional enqueue) ──────────────────────────────────┤
  ├─ worker-realtime (cron / high-frequency flows) ───────────┤
  └─ worker-heavy (PDF/OCR, bulk export) ─────────────────────┘

misc-core Postgres (172.16.20.10)
  ├─ hatchet (metadata, TZ=UTC)     ← control plane only
  └─ <app OLTP DBs>                 ← domain facts stay here
```

| Piece         | Where                                                                                         |
| ------------- | --------------------------------------------------------------------------------------------- |
| Control plane | `orchestrator` namespace — this addon                                                         |
| Workers       | **App** namespaces — outbound gRPC only                                                       |
| Metadata DB   | `misc-core` database `hatchet` (`TZ=UTC`)                                                     |
| UI            | `https://orchestrator.lab.papita` via ingress-nginx TLS (**not** public Envoy)                |
| gRPC          | `hatchet-lite-grpc.orchestrator.svc.cluster.local:7070` (`SERVER_GRPC_INSECURE=t` in-cluster) |
| Metrics       | `:9090/metrics` via `k8s-monitor` API-proxy                                                   |
| Tenants       | One Hatchet tenant per consumer env (e.g. `piggies-preprod`, `piggies-prod`)                  |

**Why shared control plane + app-scoped workers**

1. One `hatchet-lite` Pod (~41 MiB idle) serves many apps via Hatchet tenants + scoped tokens.
2. No cross-namespace `batch/jobs` / Pod create — workers dial out; NFS-backed etcd sees no Job churn.
3. Until Canal enforces NetworkPolicy, isolation = tenant tokens + app namespaces + Postgres roles.

---

## `energy-save` budget

Target worker plane: **2 × 4 vCPU / 8 GiB**. The original combined request envelope was ~`350m` CPU / `768Mi`. `hatchet-lite` alone now requests `500m` / `512Mi`: at `200m` / `1` CPU, sub-minute crons miss the assign window and tasks stay `QUEUED`. Combined requests are about `650–700m` CPU and ~`1 GiB`. That still fits the keep-pair. PDF/export bursts sit on the heavy-worker limit, not on the control-plane request.

| Component             | Namespace      | Req CPU / Mem           | Notes                                                       |
| --------------------- | -------------- | ----------------------- | ----------------------------------------------------------- |
| `hatchet-lite`        | `orchestrator` | `500m` / `512Mi`        | Limits `2` / `2Gi`. Matches `hatchet-lite-deployment.yaml`. |
| App `worker-realtime` | app ns         | `50–100m` / `192–256Mi` | Cron scans, outbox, projector                               |
| App `worker-heavy`    | app ns         | `100m` / `256Mi`        | PDF/OCR; limits higher; isolate from realtime               |

Keep heavy and realtime as **separate** Deployments so an OCR OOM cannot stall outbox/projector.

---

## Metadata DB & capacity

- Dedicated role/DB: `stacks/k8s-ha/addons/orchestrator/sql/01-create-hatchet-db.sql`
- `ALTER DATABASE hatchet SET timezone TO 'UTC'`
- `misc-core` `max_connections = 200` (shared with app pools)
- Bound Hatchet pool (`DATABASE_POSTGRES_MAX_CONNS` / `SERVER_LIMITS_*`); enable cleanup/retention so NFS `PGDATA` does not bloat
- Prefer **on-demand or low-rate** triggers for chatty loops (outbox); avoid hundreds of empty workflow runs/sec when idle

---

## Networking & DNS

- CoreDNS host: `orchestrator.lab.papita` → `172.16.30.50` (`stacks/k8s-ha/addons/helm-deploy/coredns-piggies-hosts.yaml`)
- Ingress TLS: Secret `orchestrator/hatchet-lite-tls` (lab self-signed; rotate via openssl notes in `ingress.yaml`)
- Cookie/UI: HTTPS on LAN or Tailscale only (`SERVER_AUTH_COOKIE_INSECURE=f`); do **not** publish on `*.agroinversionesrbsas.com`
- Consumer NetworkPolicies must allow egress TCP/7070 to namespace `orchestrator` (and HTTPS for Cognito sinks when the realtime worker hosts outbox)

---

## Observability

Scrapes go through the apiserver proxy (Prometheus on CT 231 cannot reach Pod CIDR).

1. **Engine:** `orchestrator/hatchet-lite:metrics` → `/metrics` (job already in `stacks/k8s-monitor/addons/prometheus/prometheus.yml`)
2. **Alert rules:** `stacks/k8s-monitor/addons/prometheus/rules/orchestrator.yml` (`HatchetLiteDown`, failed-task rate, queue→assign p95, zero worker slots)
3. **App workers (optional):** expose worker health / `outbox_lag_seconds_max` on a ClusterIP and add a matching API-proxy job per environment

Useful signals: failed task rate, scheduling timeouts, queue→assign latency, app outbox lag.

**Capacity guardrails (energy-save / keep-pair):**

| Knob                        | Target                                  | Notes                                                        |
| --------------------------- | --------------------------------------- | ------------------------------------------------------------ |
| `DATABASE_MAX_CONNS` (Lite) | `80`                                    | Leave headroom vs misc-core `max_connections=200`            |
| Outbox / projector cron     | `*/60 * * * * *`                        | Pair with `CANCEL_NEWEST`; `*/30` still multi-second flushes |
| Receipt extract reconcile   | `*/5 * * * *`                           | Drains stranded `pending` if API enqueue fails               |
| Heavy worker slots          | `1`                                     | OCR/PDF; raise only with free Lite pool                      |
| Realtime slots              | `2`                                     | Scans + relay/projector                                      |
| Hatchet tenants             | `piggies-preprod` / `piggies-prod` only | Never trigger app workflows on `default`                     |
| Default tenant              | crons disabled + workflows paused       | `scripts/disable-default-tenant-crons.sh` after cutover      |

Acceptance helper: `stacks/k8s-ha/addons/orchestrator/scripts/acceptance-check.sh`.

---

## Consumer contract

Each app onboards without changing this addon’s Terraform/Helm state:

1. Create a Hatchet **tenant** (one per env): `stacks/k8s-ha/addons/orchestrator/scripts/create-tenant.sh`.
2. Mint `HATCHET_CLIENT_TOKEN` and patch the app Secret: `scripts/mint-tenant-token.sh <slug> <name> <ns> <secret>`.
3. Point workers at `HATCHET_CLIENT_HOST_PORT=hatchet-lite-grpc.orchestrator.svc.cluster.local:7070` (`TLS_STRATEGY=none` in-cluster).
4. Deploy app-owned `worker-realtime` / `worker-heavy` (or equivalent) via hub `dispatch-helm-deploy.yml` (prod) or local preprod script.
5. Register **workflows/tasks in the app image** (names, crons, concurrency, handlers). Hub docs do not own domain DAG logic.
6. Dual-run with legacy pollers until SKIP LOCKED / alert-dedupe / lag SLOs are verified, then disable legacy Deployments in Helm values.

**Hub invariant:** `hatchet-lite` mounts a **PVC at `/config`** (not `emptyDir`). Lite
writes JWT/cookie keysets there; wiping them invalidates every consumer token
(`UNAUTHENTICATED: invalid auth token`). Remint tokens only after intentional key
rotation.

**RBAC:** `stacks/k8s-ha/addons/helm-deploy/rbac-piggies.yaml` already covers Deployments/Secrets/etc. No cluster-wide Job privileges required for Hatchet workers.

---

## Phased cutover (hub view)

| Phase | Hub                                 | Consumer (Piggies example)                                     |
| ----- | ----------------------------------- | -------------------------------------------------------------- |
| 0     | Addon + PG18 + CoreDNS + Prometheus | —                                                              |
| 1     | Tokens / tenants                    | `#171` receipt-extract → `worker-heavy`                        |
| 2     | Soak / alerts                       | `#173` scans + `#174` outbox/projector → `worker-realtime`     |
| 3     | Optional NFS RWX for artifacts      | `#175` export/import; prod dual-run then retire legacy workers |

**Rollback:** scale `hatchet-lite` and/or app Hatchet workers to 0; re-enable legacy Deployments. Domain tables stay in the app DB; Hatchet metadata is isolated.

---

## Apply pointer

Operational apply steps: [`stacks/k8s-ha/addons/orchestrator/README.md`](../stacks/k8s-ha/addons/orchestrator/README.md).

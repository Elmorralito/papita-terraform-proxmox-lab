# Proposed Orchestrator Implementation Strategy for `k8s-ha` (Issue #88)

**Status:** Research accepted + **addon scaffolding in-tree** (`stacks/k8s-ha/addons/orchestrator/`). Live cluster/DB apply still gated on PG18 smoke + Secret creation. Formal engine DEC recorded on `Elmorralito/Piggies-VetPharma-Track#171`.
**Related issues:** `Elmorralito/papita-terraform-proxmox-lab#88` · `Elmorralito/Piggies-VetPharma-Track#171–#175`
**Companion benchmark:** [orchestrator-benchmark-issue-88.md](./orchestrator-benchmark-issue-88.md)
**Proposed Primary Engine:** **Hatchet (`hatchet-lite:v0.114.2`, Postgres-only v1 mode)** (with Prefect 3.9.3 documented in §9 as the `#171` DEC fallback)

---

## 1. Architecture & Multi-App Topology

Deploy Hatchet as a **shared cluster addon** on `k8s-ha` in a dedicated `orchestrator` namespace, while each consumer application (`piggies-vetpharma`, `piggies-vetpharma-preprod`, and future lab apps) runs **its own outbound gRPC worker Deployments** inside its own namespace using its own container image and scoped Hatchet tenant API token (`HATCHET_CLIENT_TOKEN`).

```text
LAN / Tailscale Operator ──► ingress-nginx (172.16.30.50) ──► orchestrator.lab.papita (Hatchet UI/REST :8888)
                                                                       │
k8s-monitor (CT 231, 172.16.20.11)                                     ▼
  └─► API VIP (172.16.30.10:6443/services/proxy) ──────► orchestrator/hatchet-lite (:9090/metrics)
                                                       └─► piggies-*/worker-realtime (:8001/metrics)
                                                                       ▲
piggies-vetpharma (prod) & piggies-vetpharma-preprod                   │ gRPC (:7070, ClusterIP)
  ├─ backend API (enqueue via hatchet-sdk) ────────────────────────────┤
  ├─ worker-realtime (outbox, projector, cron scans) ──────────────────┤
  └─ worker-heavy (PDF/OCR #171, Insights export #175) ────────────────┴─► NFS CSI PVC (RWX)
                                                                       │
misc-core (CT 230, 172.16.20.10, postgres:18) ◄────────────────────────┘
  ├─ database: hatchet (dedicated role, TZ=UTC)
  └─ database: piggies (existing app OLTP)
```

### Why Shared Control Plane + App-Scoped Workers

1. **Zero duplicate control-plane RAM:** One `hatchet-lite` Pod (`~41 MiB` idle RSS) serves `piggies-vetpharma`, `piggies-vetpharma-preprod`, and future lab apps via native **Hatchet Tenants** (each environment/app gets a separate tenant + isolated `HATCHET_CLIENT_TOKEN`).
2. **Zero cross-namespace K8s RBAC escalation:** Workers initiate **outbound** gRPC connections to `hatchet-lite.orchestrator.svc.cluster.local:7070`. Neither `hatchet-lite` nor `github-deploy-piggies` needs `batch/jobs` or `pods/create` across namespaces, and **NFS-backed etcd experiences zero Pod/Job churn**.
3. **Note on CNI isolation:** `k8s-ha` currently uses **Flannel** (`stacks/k8s-ha/addons/edge/README.md` notes `NetworkPolicy` enforcement awaits Canal migration). Until Canal is enabled, tenant isolation relies on Hatchet's scoped tenant tokens, separate app namespaces, and separate Postgres roles (`misc-core`).

---

## 2. `energy-save` Resource Budget & Pod Sizing

Target worker plane in `energy-save`: **2 workers × 4 vCPU / 8 GiB RAM (`8 vCPU / 16 GiB` total)**.

| Component                        | Namespace                   |  Replicas  | CPU Req / Limit  | Mem Req / Limit    | Notes                                                                   |
| -------------------------------- | --------------------------- | :--------: | ---------------- | ------------------ | ----------------------------------------------------------------------- |
| `hatchet-lite`                   | `orchestrator`              |     1      | `100m` / `500m`  | `128Mi` / `512Mi`  | Measured idle RSS: `40.86 MiB`                                          |
| `piggies-worker-realtime` (prod) | `piggies-vetpharma`         |     1      | `100m` / `500m`  | `192Mi` / `512Mi`  | Replaces `outbox`, `projector`, `scans`; `max_runs=8`                   |
| `piggies-worker-heavy` (prod)    | `piggies-vetpharma`         |     1      | `100m` / `1500m` | `256Mi` / `1536Mi` | Replaces `worker-receipt-extract` + handles `#175`; `max_runs=1` or `2` |
| `piggies-worker` (preprod)       | `piggies-vetpharma-preprod` |     1      | `50m` / `500m`   | `192Mi` / `512Mi`  | Consolidated preprod worker (replaces 4 ad-hoc pods)                    |
| **Total Orchestrator + Workers** | —                           | **4 Pods** | **`350m` req**   | **`768 MiB` req**  | Fits inside `energy-save` with ~9+ GiB headroom                         |

### Retirements Net Savings (`Piggies-VetPharma-Track`)

Consolidating legacy worker Deployments (`worker-outbox`, `worker-projector`, `worker-scans`, `worker-receipt-extract`) in prod + preprod removes ~8 standalone Python pods (~`85–111 MiB` RSS each observed live) and replaces them with 3 consolidated Hatchet worker pods + 1 `hatchet-lite` pod (**near-zero net RAM increase** while adding full UI, retries, cron, rate-limits, and observability).

### Burst Isolation (`#171` & `#175`)

- Keep `piggies-worker-heavy` separate from `piggies-worker-realtime` with `max_runs=1` (or `2`) and `podAntiAffinity` preferred across `k8s-worker-01` and `k8s-worker-02`.
- If a malformed PDF triggers an OOM in `worker-heavy`, `outbox` and `projector` (`#174`) in `worker-realtime` remain completely unaffected, and Hatchet retries the failed extraction run idempotently.

---

## 3. Metadata DB (`misc-core`) & Storage (`nfs-csi`)

### 3.1 PostgreSQL 18 on `misc-core` (`172.16.20.10`)

`misc-core` runs `docker.io/library/postgres:18` with **`2 vCPU / 4096 MiB RAM / swap = 0`** (`modules/misc-core/main.tf`).

1. **Pre-cutover verification gate (mandatory):** Run a disposable container smoke test of `hatchet-lite:v0.114.2` against `postgres:18` (with `TZ=UTC`) to confirm all 180+ Goose migrations and runtime queries succeed on PG 18 before creating the prod database.
2. **Dedicated DB & Role:** Create an isolated `hatchet` role and `hatchet` database on `172.16.20.10` (`ALTER DATABASE hatchet SET timezone TO 'UTC';` — Hatchet requires UTC).
3. **Connection Budget (`swap=0` safety):**
   - `hatchet-lite` opened **22–24 idle connections** in our benchmark.
   - Verify `max_connections` on `misc-core` Postgres is set to **`200`** (default PG is `100`, which would be tight once FastAPI pods + workers + Hatchet share CT 230).
   - Tune Hatchet's database configuration (`config/database.yaml` or `DATABASE_POSTGRES_MAX_CONNS` / `SERVER_LIMITS_*`) so Hatchet's total pool stays bounded (`<= 25` connections) and configure retention/cleanup (`SERVER_CLEANUP_*` / partition retention) so NFS-backed `PGDATA` (128 GiB) does not bloat unboundedly.
   - **Rule for `#174` (`outbox` & `projector`):** Do **not** fire 100s of empty Hatchet workflow runs/sec on an idle polling loop. Either:
     - Trigger a Hatchet `outbox.flush` event **on demand** from the FastAPI UoW post-commit hook (debounced/batched via Hatchet concurrency key `GROUP_ROUND_ROBIN` / `CANCEL_IN_PROGRESS` or `1–5 s` scheduled cron fallback), **or**
     - Run a lightweight continuous async loop inside `worker-realtime` registered as a long-lived Hatchet worker health-monitored task, keeping Hatchet's `hatchet` DB write rate near zero when idle while preserving `< 1 s` `outbox_lag_seconds_max`.

### 3.2 Artifact Storage (`nfs-csi`) for `#175`

- Provision a `ReadWriteMany` (`nfs-csi`) PVC per environment (`piggies-exports-pvc`, e.g., `10Gi` quota/request) mounted on both `piggies-vetpharma-backend` (read-only or read-write) and `piggies-worker-heavy` (read-write) under `/var/app/artifacts/<tenant_id>/<job_id>/`.
- Enforce path-level tenant verification in the FastAPI download endpoint (`#175` acceptance criteria) and a periodic cleanup cron flow for expired export artifacts.

---

## 4. Networking, CoreDNS, Auth & RBAC

### 4.1 Internal DNS & Ingress (LAN / Tailscale Only)

- **Do NOT expose the orchestrator UI on public Envoy Gateway (`*.agroinversionesrbsas.com`).**
- Expose `hatchet-lite` HTTP/UI (`:8888`) via `ingress-nginx` (`172.16.30.50`) with TLS and internal hostname `orchestrator.lab.papita`.
- Update `stacks/k8s-ha/addons/helm-deploy/coredns-piggies-hosts.yaml` (or add a shared `coredns-lab-hosts.yaml`) with:
  ```text
  172.16.30.50 orchestrator.lab.papita
  ```
- Keep gRPC (`:7070`) strictly `ClusterIP` (`hatchet-lite-grpc.orchestrator.svc.cluster.local:7070`) inside the cluster; set `SERVER_GRPC_INSECURE=t` for in-cluster service traffic (or internal cluster-CA TLS later).
- Set `SERVER_AUTH_COOKIE_DOMAIN=orchestrator.lab.papita` and `SERVER_AUTH_COOKIE_INSECURE=f` (over TLS ingress) or `t` if HTTP-only during LAN bootstrap; disable `SERVER_AUTH_BASIC_AUTH_ENABLED` once admin user/tokens are seeded, or manage admin secret in cluster Secret.

### 4.2 RBAC & `papita-lab-helm` Integration

- **`stacks/k8s-ha/addons/helm-deploy/rbac-piggies.yaml`:** Current `helm-deploy` Role already covers `deployments`, `secrets`, `configmaps`, `persistentvolumeclaims`, `services`, and `horizontalpodautoscalers`. **No cluster-wide or `batch/jobs` expansion is required for Hatchet workers.**
- **Hub addon (`stacks/k8s-ha/addons/orchestrator/`):** Manage the shared `orchestrator` namespace, `hatchet-lite` Deployment/Service/Ingress/Secret template, and `ServiceAccount` in `stacks/k8s-ha/addons/orchestrator/` (applied out-of-band alongside `addons/edge/` and `addons/helm-deploy/`, keeping Terraform state clean per `docs/HELM-INTEGRATOR.md`).
- **Consumer (`Piggies-VetPharma-Track`):** Add `worker-realtime` and `worker-heavy` Deployments + `HATCHET_CLIENT_TOKEN` Secret ref inside `deploy/helm/piggies-vetpharma/` and deploy through `dispatch-helm-deploy.yml` (`environment: papita-lab-helm`).

---

## 5. Observability (`k8s-monitor`, CT 231)

External Prometheus on CT 231 (`172.16.20.11`) **cannot route to Pod CIDR `10.244.0.0/16`**, and `stacks/k8s-monitor/addons/k8s/prometheus-rbac.yaml` already grants `services/proxy` (`get`, `list`, `watch`) to `prometheus-external`.

Add two API-proxy scrape jobs to `stacks/k8s-monitor/addons/prometheus/prometheus.yml` (mirroring the existing `kube-state-metrics` job):

1. **Hatchet Engine Metrics (`orchestrator/hatchet-lite:9090`):**
   - Path: `/api/v1/namespaces/orchestrator/services/hatchet-lite:metrics/proxy/metrics`
   - Key alerts in `stacks/k8s-monitor/addons/alertmanager/`:
     - `hatchet_failed_tasks_total` rate > threshold
     - `hatchet_scheduling_timed_out` > 0
     - `hatchet_queued_to_assigned_time_seconds` p95 > 5 s
2. **Piggies Worker Metrics (`piggies-vetpharma/piggies-worker-realtime:8001`):**
   - Expose `HATCHET_CLIENT_WORKER_HEALTHCHECK_ENABLED=true` + Prometheus gauge **`outbox_lag_seconds_max`** (`#174`) on a `ClusterIP` Service port (`:8001/metrics`).
   - Scrape via `/api/v1/namespaces/piggies-vetpharma/services/piggies-worker-realtime:metrics/proxy/metrics` (and same for `piggies-vetpharma-preprod`).

---

## 6. Phased Rollout & Cutover Plan

1. **Phase 0 — Hub Bootstrap & PG 18 Verification:**
   - Verify `hatchet-lite:v0.114.2` migrations against `postgres:18` (`TZ=UTC`).
   - Provision `hatchet` DB/role on `misc-core` (`172.16.20.10`), confirm `max_connections=200`.
   - Deploy `stacks/k8s-ha/addons/orchestrator/` (`hatchet-lite` + `ingress-nginx` + CoreDNS `orchestrator.lab.papita`).
   - Add API-proxy scrape jobs to `k8s-monitor` and verify `hatchet_*` metrics in Prometheus/Grafana (`172.16.0.99:3000`).
2. **Phase 1 — Preprod Tenant & `#171` (Receipt PDF/OCR):**
   - Create `piggies-preprod` tenant in Hatchet; store `HATCHET_CLIENT_TOKEN` in `piggies-vetpharma-preprod`.
   - Deploy `worker-heavy` + `worker-realtime`; verify `/v1/procurement/receipt-imports` enqueues without blocking FastAPI and transitions `receipt_extraction_run` idempotently.
3. **Phase 2 — `#173` (Scans) & `#174` (Outbox/Projector) in Preprod:**
   - Register 5/6-field cron workflows (`lot_expiry`, `vfd_expiry`, `reorder_policy_eval`).
   - Port `outbox` (`FOR UPDATE SKIP LOCKED` + Cognito Admin sink) and `projector` (advisory lock + `projector_checkpoint`), verify `outbox_lag_seconds_max` metric and zero double-publishing.
   - Retire `piggies-vetpharma-worker-scans`, `worker-outbox`, `worker-projector`, `worker-receipt-extract` in preprod.
4. **Phase 3 — `#175` (Insights Export/Import) & Prod Cutover:**
   - Bind `nfs-csi` `RWX` PVC for tenant-isolated export artifacts; deploy via `dispatch-helm-deploy.yml` (`papita-lab-helm`).
   - Create `piggies-prod` Hatchet tenant, deploy prod workers alongside legacy workers briefly in drain mode, verify lag SLOs, then set legacy worker replica counts to `0` / remove from Helm chart.

### Rollback Strategy

- Because `hatchet-lite` does not alter domain UoW tables in `piggies` DB, rollback during cutover is non-destructive: disable Hatchet enqueue flag in FastAPI (or scale Hatchet workers to `0`) and scale legacy worker Deployments back to `1`.

---

## 7. Multi-App Onboarding Pattern (Issue #88 Reuse)

To onboard a second lab application onto `k8s-ha`:

1. Create a new Hatchet tenant in `orchestrator.lab.papita` and mint a scoped `HATCHET_CLIENT_TOKEN`.
2. Store the token Secret in the new app's own namespace and point `HATCHET_CLIENT_SERVER_URL=hatchet-lite-grpc.orchestrator.svc.cluster.local:7070` (or `HATCHET_CLIENT_HOST_PORT` per SDK version).
3. Deploy app-owned worker `Deployment`(s) via `dispatch-helm-deploy.yml` and add a matching API-proxy scrape target in `k8s-monitor` if custom app metrics are exported.

---

## 8. Issue #88 Acceptance Criteria Mapping (Pending Approval & Execution)

- [ ] Orchestrator deployment model (proposed: shared `orchestrator` namespace, `hatchet-lite` addon, tenant-token isolation, `energy-save` requests/limits totaling `350m` CPU / `768 MiB` RAM) reviewed and approved for `k8s-ha`.
- [ ] `misc-core` `postgres:18` compatibility smoke-tested, `hatchet` DB/role provisioned (`TZ=UTC`, `max_connections=200`), and `nfs-csi` `RWX` PVC created for `#175`.
- [ ] RBAC verified in live cluster (`rbac-piggies.yaml` requires no cross-namespace Pod/Job creation privileges for Hatchet workers; shared `orchestrator` addon RBAC applied).
- [ ] `k8s-monitor` API-proxy scrape configs applied for `:9090/metrics` and `outbox_lag_seconds_max`.
- [ ] `piggies-vetpharma-track` preprod & prod cutover verified via `dispatch-helm-deploy.yml` (`papita-lab-helm`).

---

## 9. Fallback Strategy: Prefect 3 (`prefect-server` 3.9.3)

If the `#171` DEC mandates a classic Python `@flow`/`@task` orchestrator instead of Hatchet:

1. Deploy `prefect/prefect-server` (`2026.11.13192421`) in **single-pod mode** (`backgroundServices.runAsSeparateDeployment=false`, `postgresql.enabled=false`, `redis.enabled=false`) with `500m`/`512Mi` requests (`182.9 MiB` measured idle RSS) backed by `misc-core` Postgres (`pg_trgm` enabled).
2. Protect the UI/API behind `ingress-nginx` + oauth2-proxy / Envoy Cognito OIDC (since Prefect OSS only has one global shared `PREFECT_SERVER_API_AUTH_STRING` and no RBAC).
3. Use a **hybrid worker model** to protect NFS-backed etcd:
   - Run `#174` (`outbox` + `projector`) as a **long-lived `flow.serve()` Deployment** (zero `batch/v1` Job creation).
   - Run `#171` (PDF/OCR), `#173` (scans), and `#175` (exports) on a **`kubernetes` work pool** (`prefect/prefect-worker`, `100m`/`256Mi`), granting `batch/jobs` + `pods` RBAC only inside each app's own namespace.

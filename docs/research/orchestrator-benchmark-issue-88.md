# Orchestrator Research & Benchmark for `k8s-ha` (Issue #88)

**Related issues:**

- Hub infra: `Elmorralito/papita-terraform-proxmox-lab#88`
- Upstream epic & children: `Elmorralito/Piggies-VetPharma-Track#172` (epic), `#171` (receipt PDF/OCR + engine DEC), `#173` (expiry/reorder scans), `#174` (outbox relay + stock projector), `#175` (Insights export/import)

**Date:** 2026-11-16
**Scope:** Evaluate all relevant orchestrator frameworks and benchmark the top contenders against the current PVE (`pvecm-oldtimers`), `k8s-ha` (`energy-save` profile), `misc-core` PostgreSQL 18, NFS CSI, and `k8s-monitor` constraints.

---

## 1. Executive Summary

**Recommended Primary Engine:** **Hatchet (`hatchet-lite` v1, Postgres-only mode)**
**Recommended Runner-Up (if `#171` DEC requires a classic Python `@flow` orchestrator):** **Prefect 3 (`prefect-server` 3.9.3 single-pod + hybrid worker)**

On `k8s-ha`'s day-to-day **`energy-save` profile (2 workers × 4 vCPU / 8 GiB RAM = 8 vCPU / 16 GiB total)** and **NFS-backed etcd control planes**, traditional data orchestrators (Airflow, Dagster, Mage, Kestra) and Pod-per-step engines (Argo Workflows) either consume excessive baseline memory or amplify Kubernetes API/etcd churn.

Live container benchmarking against PostgreSQL shows why **Hatchet (`hatchet-lite:v0.114.2`)** leads on both resource efficiency and workload fit:

| Metric                              |              Hatchet Lite (`v0.114.2`) |                                      Prefect 3 (`3.9.3`) |        Windmill (`1.875.0`) |            Dagster (`1.13.30`, empty) |
| ----------------------------------- | -------------------------------------: | -------------------------------------------------------: | --------------------------: | ------------------------------------: |
| **Control-plane image size**        |                             **273 MB** |                                                  1.15 GB |                     6.64 GB |                               2.27 GB |
| **Cold start + DB migrations**      |                             **4.34 s** |                                                   6.62 s |             5.09 s (server) |                          5.61 s (web) |
| **Idle control-plane RSS**          |                          **40.86 MiB** |                                                182.9 MiB | 252.78 MiB (app + 1 worker) | 262.5 MiB (web + daemon, 0 user-code) |
| **Open PG connections (idle)**      |                                  22–24 |                                                    **7** |                          10 |                  1 (before user-code) |
| **Native OSS multi-tenancy / RBAC** |                                **Yes** |                                 No (1 shared basic-auth) |      Partial (OSS/EE split) |                  No (OSS has no auth) |
| **Native Prometheus `/metrics`**    | **Yes (`:9090/metrics`, `hatchet_*`)** | Worker/client flags (`404` on server `/metrics` default) |       Yes (`:8000/metrics`) |                          Self-managed |
| **K8s Pod/Job churn for `#174`**    |     **Zero** (persistent gRPC workers) |                    Zero only if hybrid `serve()`/Process |      **Zero** (worker pool) |              High if `K8sRunLauncher` |

Key caveats for Hatchet (`hatchet-lite`):

1. **PostgreSQL connection count on `misc-core`:** `hatchet-lite` opened 22–24 idle Postgres connections in testing (even with `DATABASE_MAX_CONNS=10` passed via env, because internal sub-pools open separate pools). `misc-core` (`2 vCPU / 4 GiB / swap=0`) must size `max_connections` (e.g., `150–200`) and tune Hatchet DB pool settings before cutover, and **PostgreSQL 18 compatibility must be smoke-tested** prior to production deploy.
2. **Burst OOM isolation:** Because Hatchet dispatches over gRPC to persistent worker pods rather than ephemeral `batch/v1` Jobs, CPU/RAM-heavy jobs (`#171` PDF/OCR, `#175` Insights export) should run in a dedicated `worker-heavy` Deployment (`max_runs=1` or `2`) isolated from the `worker-realtime` Deployment (`#174` outbox/projector).

---

## 2. Cluster Resource Budget & Live Telemetry

### 2.1 PVE & `k8s-ha` Hardware Envelope

From `modules/cluster-facts/main.tf`, `stacks/k8s-ha/infra/main.tf`, `stacks/misc-core/infra/main.tf`, and `stacks/k8s-monitor/infra/variables.tf`:

- **Active PVE cluster (`pvecm-oldtimers`):** 3 hypervisors (`pve-001`, `pve-003`, `pve-004`; `pve-002` has left the cluster) with external QDevice (`172.16.0.99`) and TrueNAS SCALE NFS (`172.16.0.236` / `172.16.0.100`).
- **Kubernetes `energy-save` profile (default in `stacks/k8s-ha/infra/variables.tf`):**
  - **Control Planes (`k8s-cp-01..03`):** 3 × `2 vCPU / 4096 MiB` (stacked etcd on `truenas-nfs-main`).
  - **Workers (`k8s-worker-01..02`):** **2 × `4 vCPU / 8192 MiB` = 8 vCPU / 16 GiB RAM total**.
- **Kubernetes `full` profile (scale-out via `stacks/k8s-ha/scripts/scale-capacity.sh out`):**
  - 3 × `4 vCPU / 8192 MiB` CPs + 5 × `6 vCPU / 12288 MiB` workers = `30 vCPU / 60 GiB` worker capacity.
- **External Postgres (`misc-core`, CT 230 at `172.16.20.10`):**
  - Unprivileged OCI LXC running `docker.io/library/postgres:18` with **`2 vCPU / 4096 MiB RAM / swap = 0`**, PGDATA on `truenas-nfs-main` (128 GiB). Shared with `piggies-vetpharma` prod transactional workloads.
- **External Monitoring (`k8s-monitor`, CT 231 at `172.16.20.11`):**
  - Debian LXC (`4 vCPU / 8192 MiB`) running Prometheus + Alertmanager (`stacks/k8s-monitor/addons/prometheus/prometheus.yml`). **Cannot route directly to Pod CIDR `10.244.0.0/16`**; scrapes cluster services via the K8s API service proxy (`/api/v1/namespaces/.../proxy/metrics`) or LAN endpoints.
- **Storage & Network:**
  - `nfs-csi` (`nfs-subdir-external-provisioner`) backed by TrueNAS `172.16.0.100:/mnt/main_data_storage/k8s-csi` (`ReadWriteMany` supported).
  - CNI is **Flannel** (per `stacks/k8s-ha/addons/edge/README.md`, `NetworkPolicy` is not enforced until Canal migration).

### 2.2 Live Cluster Baseline & Slow-Storage Finding

Read-only inspection of the live `k8s-ha` cluster (currently running in `full` mode with both `piggies-vetpharma` prod and `piggies-vetpharma-preprod` deployed) revealed two critical sizing and stability realities:

1. **Baseline non-orchestrator memory footprint on workers (`kubectl top pods -A`, 2026-11-16):**
   - **Cluster addons on workers:** `envoy-public` (`122 MiB`), `envoy-gateway` (`31 MiB`), `ingress-nginx` (`97 MiB`), `cert-manager` 3 pods (`103 MiB`), `coredns` ×2 (`129 MiB`), `metrics-server` (`39 MiB`), `metallb` controller + speakers (`~95 MiB`), `kube-state-metrics` (`19 MiB`), `nfs-csi` (`6 MiB`), `tailscale` proxies ×2 (`220 MiB`), plus per-worker `kube-flannel` (`~65 MiB` ×2), `kube-proxy` (`~80 MiB` ×2), `node-exporter` (`~25 MiB` ×2) → **~1.1–1.2 GiB RSS**.
   - **App pods (`piggies-vetpharma` + `piggies-vetpharma-preprod`, excluding retired workers):** `backend` ×2 (`177 + 164 MiB`), `frontend` ×2 (`72 + 54 MiB`), `redis` ×2 (`13 + 3 MiB`), `preprod postgres-0` (`57 MiB`) → **~540 MiB RSS** (plus request-spike headroom).
   - **OS/kubelet/containerd overhead across 2 VMs:** ~1.5–2.0 GiB.
   - **Available `energy-save` worker headroom for orchestrator + workers + bursts:** **~10–11 GiB RAM** and **~6.0–6.5 vCPU** (and because Kubernetes schedules on `resources.requests`, orchestrator baseline `requests` should stay **≤ 1.0 GiB RAM / ≤ 500m CPU** to preserve comfortable bin-packing and PDF/OCR + export burst capacity).
2. **NFS-backed etcd sensitivity (`patch-cp-slow-storage.sh` + live restart counts):**
   - Because VM root disks reside on `truenas-nfs-main`, `stacks/k8s-ha/scripts/patch-cp-slow-storage.sh` raises etcd `--heartbeat-interval=2000` and `--election-timeout=20000`.
   - Live pods relying on apiserver watches or Kubernetes `Lease` leader election showed substantial historical restart counts (`kube-controller-manager` 483–1,302 restarts, `kube-scheduler` 490–1,245, `nfs-csi` 501, `envoy-gateway` 379, `kube-state-metrics` 151).
   - **Architectural takeaway:** Any orchestrator that creates thousands of short-lived Kubernetes `Pod`/`Job` objects or relies on high-frequency apiserver churn will degrade etcd stability on `k8s-ha`.

---

## 3. Workload Requirements Matrix (`#171–#175` + `#88`)

| Issue      | Workload                                         | Pattern                                       | Latency / Frequency              | Key Constraints                                                                                                |
| ---------- | ------------------------------------------------ | --------------------------------------------- | -------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| **`#171`** | Receipt PDF / OCR extraction                     | Event-triggered, bursty CPU/RAM (`pypdf`/OCR) | Seconds–minutes per receipt      | Must import `modules/backend`, idempotent on `receipt_extraction_run`, tenant-scoped, non-blocking API enqueue |
| **`#173`** | Lot expiry, VFD expiry, reorder eval             | Scheduled cron (`run_*_all_tenants`)          | Periodic (minutes–daily)         | Short-lived DB session per tenant, alert dedupe, `scheduled_job_run` tracking                                  |
| **`#174`** | Outbox relay (Cognito sink) + stock projector    | **Always-on / high-frequency**                | **Sub-second to few-second lag** | `FOR UPDATE SKIP LOCKED` + per-tenant advisory lock / `projector_checkpoint`, expose `outbox_lag_seconds_max`  |
| **`#175`** | Heavy Insights CSV export & bulk settings import | Async I/O + artifact generation               | Seconds–minutes on demand        | Tenant-isolated artifact storage (`nfs-csi` `RWX`), status polling, safe retry                                 |
| **`#88`**  | Shared lab platform                              | Multi-app control plane                       | Continuous                       | Fit `energy-save`, external PG on `misc-core`, `k8s-monitor` visibility, clean RBAC & `papita-lab-helm` deploy |

---

## 4. Orchestrator Landscape Evaluation

Ten orchestrator and task-queue architectures were evaluated using upstream Helm charts (`helm show values` / `helm template`), published benchmarks, and architectural analysis:

### 4.1 Evaluated Candidates

1. **Hatchet (`v0.114.2`, MIT):** Go control plane + React UI backed by PostgreSQL (`SERVER_TASKQUEUE_KIND=postgres` in v1 eliminates RabbitMQ). Workers connect outbound via gRPC using `hatchet-sdk` (Python). Supports native multi-tenancy, scoped API tokens, 6-field sub-minute cron, event triggers, concurrency keys, retries, and Prometheus `/metrics`.
2. **Prefect 3 (`3.9.3`, Apache-2.0):** Python FastAPI server + UI + background services (can run in **1 Pod** when `backgroundServices.runAsSeparateDeployment=false` with `redis.enabled=false`). Supports `Kubernetes` work pools (isolated Job per run) and `Process`/`.serve()` workers (no Job churn). OSS lacks multi-tenant RBAC (single shared basic-auth string).
3. **Windmill (`1.875.0`, AGPLv3):** Rust/Go control plane + sandboxed multi-language workers (`nsjail`). Very fast dispatch and low idle RAM (`252.8 MiB` for server + 1 worker), but ships a **6.64 GB** container image, expects scripts/flows in Windmill's workspace paradigm rather than importing `modules/backend` directly from a Poetry/FastAPI app repo, requires `nsjail`/user-namespace tuning in K8s, and gates full SSO/RBAC/audit behind Enterprise Edition.
4. **Dagster OSS (`1.13.30`, Apache-2.0):** Asset-centric Python orchestrator requiring `dagster-webserver` + `dagster-daemon` + **at least one persistent gRPC `user-code` pod per app/environment**. Empty control plane already takes `262.5 MiB`; adding `piggies` prod + preprod + future apps multiplies idle Python RSS linearly. Asset materialization is a poor match for sub-second transactional outbox relay (`#174`), and OSS has no built-in auth/RBAC.
5. **Mage (`0.9.79`, Apache-2.0 / Pro commercial):** Notebook/ETL UI in a single large Python/Tornado/Next pod (`~800 MiB–1.5 GiB+` under load). The `k8sExecutorConfig` per-block K8s executor, RBAC/SSO, and Prometheus historical resource insights are gated to **Mage Pro** (commercial).
6. **Argo Workflows (`v4.1.6`, Apache-2.0):** Lightweight Go controller (`~100–300 MiB`, no DB required), but **spawns a Kubernetes Pod per workflow step**. Unsuitable for `#174` high-frequency outbox/projector on `k8s-ha`'s NFS-backed etcd, and YAML/container-first rather than Python-SDK-first.
7. **Temporal (`v1.32.2`, MIT):** Durable execution engine split across `frontend`, `history`, `matching`, `worker`, and `ui`. Official Helm deployment recommends `2–3+ GiB` RAM and heavy Postgres history-shard write throughput (`2–4 vCPU / 4+ GiB` DB) — too heavy for `energy-save` and shared `misc-core` (`2c / 4 GiB`).
8. **Kestra (`v2.0.10`, Apache-2.0 / EE):** JVM/Micronaut server (`~1–2 GiB` RAM) using heavy Postgres `JSONB` queue polling and optional `docker:dind-rootless` in its default chart. YAML/plugin-first rather than Python-first.
9. **Apache Airflow (`3.2.2`, Apache-2.0):** Heavy reference baseline (`api-server` + `scheduler` + `dag-processor` + `triggerer` + `statsd` + workers = `3–5+ GiB` RAM). Disqualified for `energy-save`.
10. **Lightweight Python Task Queues (`Procrastinate`, `Taskiq`, `Dramatiq`):** Lowest possible RAM floor (`~80–120 MiB` per worker, `Procrastinate` uses Postgres `SKIP LOCKED` + `LISTEN/NOTIFY`), but lack a shared multi-app orchestration UI, workflow DAG visibility, cron management UI, and standardized replay dashboard required by `#88`.

---

## 5. Benchmark Results

### 5.1 Upstream Helm Chart Inspection (`helm template` / `helm show values`)

Rendered locally using upstream charts (`2026-11-16`):

| Chart                                       | Chart / App Version          | Default Persistent Workloads (DB disabled)                                        | Default Resource Requests                                          | External PG Support              |
| ------------------------------------------- | ---------------------------- | --------------------------------------------------------------------------------- | ------------------------------------------------------------------ | -------------------------------- |
| `hatchet/hatchet-stack`                     | `0.21.1` / `v0.114.2`        | 3 Deployments (`api`×2, `engine`, `frontend`) + 1 StatefulSet (`rabbitmq`)        | `4.25 GiB` RAM / `1.25 vCPU` (shrinkable; `hatchet-lite` is 1 pod) | Yes (`postgres.enabled=false`)   |
| `prefect/prefect-server` + `prefect-worker` | `2026.11.13192421` / `3.9.3` | 1 Deployment (`prefect-server`) + 1 Deployment (`prefect-worker`)                 | `768 MiB` RAM / `600m` CPU                                         | Yes (`postgresql.enabled=false`) |
| `windmill/windmill`                         | `4.0.323` / `1.875.0`        | 4 Deployments (`app`×2, `extra`, `workers-default`×3, `workers-native`)           | Requests unset; `2Gi` limits each                                  | Yes (`postgresql.enabled=false`) |
| `dagster/dagster`                           | `1.13.30` / `1.13.30`        | 3 Deployments (`webserver`, `daemon`, `user-code` × N)                            | Requests unset (typically `2+ GiB` with user-code)                 | Yes (`postgresql.enabled=false`) |
| `mageai/mageai`                             | `0.2.19` / `0.9.79`          | 1 Deployment (`mageai`)                                                           | Requests unset                                                     | Yes (`extraEnvs`)                |
| `argo/argo-workflows`                       | `2.0.18` / `v4.1.6`          | 2 Deployments (`controller`, `argo-server`)                                       | Requests unset                                                     | Optional (archive only)          |
| `kestra/kestra`                             | `2.0.10` / `v2.0.10`         | 1 Deployment (`kestra-standalone` + `dind-rootless` sidecar)                      | Requests unset (JVM `1–2Gi`)                                       | Yes (`postgresql.enabled=false`) |
| `apache-airflow/airflow`                    | `1.22.0` / `3.2.2`           | 4 Deployments + 1 StatefulSet (`api`, `dag-proc`, `sched`, `statsd`, `triggerer`) | Requests unset (`3–5+ GiB` typical)                                | Yes (`postgresql.enabled=false`) |

### 5.2 Reproducible Local Container Micro-Benchmark

**Methodology:** Each top Python-compatible contender was started against a fresh `postgres:16-alpine` database on an isolated Docker bridge network on the workstation (`2026-11-16`). Cold-start latency was measured from `docker run` to HTTP readiness `200 OK` (including automated schema migrations), followed by 5–6 s idle stabilization before `docker stats --no-stream`, `pg_stat_activity` count, and `/metrics` HTTP probe.

| Framework & Image                                                             | Image Size | Cold Start (incl. migrations) |      Idle CPU |                                  Idle RSS Memory |        Idle PG Conns | Metrics Endpoint                              |
| ----------------------------------------------------------------------------- | ---------: | ----------------------------: | ------------: | -----------------------------------------------: | -------------------: | --------------------------------------------- |
| **Hatchet Lite** (`ghcr.io/hatchet-dev/hatchet/hatchet-lite:v0.114.2`)        | **273 MB** |                    **4.34 s** |         1.75% |                                    **40.86 MiB** |        24 (22 tuned) | `:9090/metrics` **200** (`hatchet_*`)         |
| **Prefect 3 Server** (`prefecthq/prefect:3.9.3-python3.11`)                   |    1.15 GB |                        6.62 s |         1.21% |                                        182.9 MiB |                **7** | `:4200/metrics` **404** (worker uses `:4201`) |
| **Windmill** (`ghcr.io/windmill-labs/windmill:1.875.0`, server + 1 worker)    |    6.64 GB |                  5.09 s (app) | 7.29% + 0.73% |                   216.4 + 36.38 = **252.78 MiB** |                   10 | `:8000/metrics` **200**                       |
| **Dagster** (`dagster/dagster-celery-k8s:1.13.30`, web + daemon, 0 user-code) |    2.27 GB |                  5.61 s (web) | 0.13% + 0.04% | 145.6 + 116.9 = **262.5 MiB** (+ user-code pods) | 1 (before user-code) | Custom / K8s                                  |

### 5.3 Published Throughput & Dispatch Latency Profile

- **Hatchet:** Documented benchmarks report **~2.5 ms** average DB write latency and **~40–48 ms** end-to-end dispatch latency at 100–500 runs/s (scaling to 1,000+ runs/s on larger DBs), making it well suited for `#174` high-frequency outbox/projector and `#171`/`#175` API-offloaded triggers.
- **Windmill:** Top raw multi-worker micro-task throughput in cross-engine benchmarks, but requires adapting code into Windmill's script/sync model (`6.64 GB` image, AGPLv3, EE-gated RBAC/SSO).
- **Prefect 3:** Typically **~0.5–2+ s** orchestration/polling latency per new flow run via API + worker poll loop (`queryInterval: 5s` default in `prefect-worker`). Well suited for `#171` PDF/OCR, `#173` scans, and `#175` exports; `#174` high-frequency outbox/projector requires a continuous loop inside a long-lived worker rather than per-event flow runs.
- **Dagster:** Designed for batch asset graphs and materialization metadata; high orchestration overhead for sub-second event dispatch.

---

## 6. Weighted Evaluation & Final Recommendation

| Criterion (Weight)                                 | Hatchet (`hatchet-lite`) | Prefect 3 (single-pod + hybrid) |       Windmill        |  Dagster OSS  |   Mage OSS   | Argo / Kestra / Temporal / Airflow |
| -------------------------------------------------- | :----------------------: | :-----------------------------: | :-------------------: | :-----------: | :----------: | ---------------------------------- |
| `energy-save` CPU/RAM Efficiency (25%)             |         **5/5**          |               4/5               |   3/5 (6.64 GB img)   |      2/5      |     2/5      | 1–3/5                              |
| `#174` High-Freq Outbox/Projector Fit (20%)        |         **5/5**          |     3/5 (needs hybrid loop)     |          4/5          |      2/5      |     1/5      | 1/5 (Argo) – 5/5 (Temporal)        |
| `#171` / `#173` / `#175` Python Codebase Fit (20%) |         **5/5**          |             **5/5**             | 3/5 (script paradigm) |      4/5      |     3/5      | 2–3/5                              |
| NFS-backed etcd / Zero Job Churn (15%)             |         **5/5**          |   3/5 (K8s pool churns Jobs)    |        **5/5**        |      3/5      |     4/5      | 1/5 (Argo) – 4/5                   |
| Multi-App Isolation & OSS Auth/RBAC (10%)          |         **5/5**          |     2/5 (needs OIDC proxy)      |    3/5 (EE gates)     | 1/5 (no auth) |     1/5      | 2–4/5                              |
| `k8s-monitor` Prometheus Observability (10%)       |         **5/5**          |               3/5               | 4/5 (EE gates depth)  |      3/5      |     2/5      | 3–4/5                              |
| **Weighted Score**                                 |       **5.00 / 5**       |          **3.65 / 5**           |     **3.60 / 5**      | **2.65 / 5**  | **2.20 / 5** | **< 2.75 / 5**                     |

### Verdict

1. **Choose Hatchet (`hatchet-lite:v0.114.2`, Postgres-only v1 mode) as the primary orchestrator for `k8s-ha` (`#88` / `#171` DEC):**
   - Uses **40.86 MiB** idle RAM and a **273 MB** image for the entire control plane (API + gRPC engine + scheduler + UI).
   - Eliminates `batch/v1` Job/Pod churn on NFS-backed etcd, avoids changing `rbac-piggies.yaml` to grant Pod/Job creation rights, runs `modules/backend` directly from the existing `piggies-vetpharma-track-backend` image, provides native OSS multi-tenancy + scoped tokens for future lab apps, and exports `hatchet_*` Prometheus metrics out of the box.
2. **Keep Prefect 3 (`prefect-server` 3.9.3) as the documented `#171` fallback** if the team prefers Prefect's `@flow`/`@task` Python ergonomics over Hatchet's durable workflow SDK—accepting `182.9 MiB` server RSS, a hybrid worker split (`serve()` for `#174` + K8s work pool for `#171`/`#175`), and external proxy auth for multi-app access.

See [orchestrator-implementation-strategy-issue-88.md](./orchestrator-implementation-strategy-issue-88.md) for the concrete deployment blueprint, sizing manifests, `misc-core` DB setup, `k8s-monitor` scrape config, and phased cutover plan.

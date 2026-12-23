# Piggies Frontend — Zero-Cost Edge Caching, Kubernetes HA & Argo CD Action Plan

**Date:** `2026-12-09`
**Scope:**

- `papita-terraform-proxmox-lab`: `stacks/aws-edge/infra/{cloudfront.tf,locals.tf}`, `stacks/k8s-ha/addons/edge/routes/piggies-public-static.yaml`, `stacks/k8s-ha/addons/argocd/apps/piggies-prod.yaml`
- `Piggies-VetPharma-Track`: `modules/frontend/next.config.ts`, `deploy/helm/piggies-vetpharma/{values.yaml,values.public.yaml,templates/frontend-deployment.yaml,templates/frontend-pdb.yaml,templates/migrate-job.yaml}`

**Status:** PRs open (`Elmorralito/Piggies-VetPharma-Track#255`, `Elmorralito/papita-terraform-proxmox-lab#140`); nothing applied to AWS or `k8s-ha` yet.

---

## Executive Summary

This plan details two **$0 incremental cost** improvements for `Piggies-VetPharma-Track` running on `k8s-ha` behind `stacks/aws-edge` and orchestrated by **Argo CD (`v3.6.4`)**:

1. **Track 1 — Kubernetes Frontend HA, Resource QoS & Argo CD Cutover Hygiene (`Piggies-VetPharma-Track`):**
   - Replace `frontend.resources: {}` (`BestEffort` QoS) with explicit `Burstable` CPU/memory requests & limits + cgroup-v2-aware Node.js heap guidance.
   - Move production frontend to **`replicas: 2`** with `RollingUpdate (maxUnavailable: 0, maxSurge: 1)`, `preStop` connection draining, soft `podAntiAffinity`, and a `policy/v1` `PodDisruptionBudget` (`minAvailable: 1`) so Argo CD rollouts and Proxmox/K8s node drains cause **zero dropped requests**.
   - Reconcile Argo CD cutover prerequisites (`migrate-job.yaml` `PreSync` hygiene, live `backend.replicas: 2` drift, `values.prod.image.yaml` live-tag pinning, and retiring push-based Helm CI).
2. **Track 2 — Multi-App CloudFront Edge Caching & Origin Offload (`papita-terraform-proxmox-lab` + `Piggies-VetPharma-Track`):**
   - Replace the single `/_next/static/*` `CachingOptimized` behavior with a **$0 custom `Host`-keyed CloudFront cache policy** (`papita-edge-static-per-host`) across all 8 static path patterns — fixing a latent multi-app wildcard cache collision bug and eliminating unnecessary `vp_session` cookie forwarding on static cache misses.
   - Add explicit `Cache-Control` headers (`max-age`, `s-maxage`, `stale-while-revalidate`, `stale-if-error`) in `modules/frontend/next.config.ts` so all **54 unhashed files under `modules/frontend/public/`** actually cache at CloudFront instead of revalidating on every request through the EC2 relay and Tailscale tunnel.
   - Align `stacks/k8s-ha/addons/edge/routes/piggies-public-static.yaml` with the same static paths.

---

## Track 1 — Deep Research: Kubernetes Frontend HA, QoS & Argo CD

### 1.1 Current Gaps Found in `Piggies-VetPharma-Track`

| Area                                             | Current State on `main`                                                                                                                                                 | Operational Risk                                                                                                                                                                                          |
| ------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| **Pod QoS (`values.yaml`)**                      | `frontend.resources: {}` (`BestEffort` QoS)                                                                                                                             | First pod killed by kubelet / kernel OOM killer under node memory pressure; kube-scheduler has no memory signal for bin-packing.                                                                          |
| **Replica count (`values.public.yaml`)**         | Inherits `frontend.replicas: 1`                                                                                                                                         | Every Argo CD rollout, image pull, or Proxmox worker drain causes frontend downtime; all singletons sit on `k8s-worker-01`.                                                                               |
| **Rollout & Drain (`frontend-deployment.yaml`)** | Default `RollingUpdate` (`25%`), no `preStop`, no `podAntiAffinity`, no `PodDisruptionBudget`                                                                           | During termination, `SIGTERM` reaches Node.js **before** Envoy Gateway / `kube-proxy` finish removing the pod IP from `EndpointSlice` → brief `502 Bad Gateway` errors on active sessions.                |
| **Live Prod Drift (`docs/MIGRATION-STATE.md`)**  | Live `backend` runs `2` replicas while chart defaults to `1`; `values.prod.image.yaml` exists on `main` (pinned at `1.43.0`) and must match live prod before first sync | First Argo CD sync would scale live `backend` down `2 → 1` without `values.public.yaml` pinning `backend.replicas: 2`, or roll an unintended image tag if `values.prod.image.yaml` drifts from live prod. |
| **Argo CD `PreSync` Hook (`migrate-job.yaml`)**  | Fixed upstream on `main` (stable name `piggies-vetpharma-migrate`, no `ttlSecondsAfterFinished`, `Sync` wave `1` for preprod)                                           | Already reconciled on `main`; verify in `argocd app diff` before first sync.                                                                                                                              |

### 1.2 Resource Sizing & Node.js 22 V8 Memory Mechanics in Cgroup v2

Verified against `Piggies-VetPharma-Track/modules/frontend/Dockerfile` (`FROM node:22-alpine`, `USER 10001:10001`, `CMD ["node", "server.js"]`) and Red Hat / Node.js container memory guidance:

- **Runtime verification (`Dockerfile`):**
  - Base image is **`node:22-alpine`** (BusyBox `/bin/sh` and `sleep` are present, so `preStop: ["/bin/sh", "-c", "sleep 5"]` is valid — unlike distroless images).
  - Entrypoint is **`CMD ["node", "server.js"]`** directly as PID 1 (no `npm` or shell wrapper), so `SIGTERM` is delivered straight to Next.js standalone `server.js` for clean graceful shutdown (exit `143`).
- **Burstable QoS target (`frontend`):**
  - Default (`values.yaml`): `requests: { cpu: 50m, memory: 128Mi }`, `limits: { cpu: 300m, memory: 384Mi }` (matches `values.preprod.yaml`).
  - Production (`values.public.yaml`): `requests: { cpu: 50m, memory: 128Mi }`, `limits: { cpu: 300m, memory: 512Mi }` × `2` replicas = **`100m CPU / 256Mi RAM` total request** (negligible on `k8s-ha`'s worker pool).
- **Node.js 22 cgroup v2 V8 heap sizing (recommended refinement):**
  - Node.js 22 reads cgroup v2 `memory.max` and automatically sizes V8's `heap_size_limit` to **~50% of the container memory limit** (~`256 MiB` heap on a `512Mi` limit, or ~`192 MiB` on `384Mi`).
  - Leaving 50% unused can cause premature V8 exit **`134`** (`FATAL ERROR: Reached heap limit`) well before hitting the `512Mi` cgroup ceiling, while setting the heap too high causes silent kernel `OOMKilled` exit **`137`** (nothing logged by Node).
  - **Best practice refinement:** Set `NODE_OPTIONS: "--max-old-space-size=384"` (~75% of the `512Mi` prod limit, leaving `128Mi` for V8 native/libuv/TLS buffers) in `values.public.yaml` `frontend.env` (or `--max-old-space-size-percentage=75` on Node `>= 22.21`). Verify live inside a pod with:
    ```bash
    node -e "console.log(Math.round(require('v8').getHeapStatistics().heap_size_limit / 1048576), 'MiB')"
    ```
- **CPU limit trade-off (`300m`):**
  - Next.js SSR + `/api/proxy/*` JSON parsing is bursty during page loads (4–5 parallel proxy GETs per workbench mount). Monitor `container_cpu_cfs_throttled_periods_total` in `k8s-monitor` (CT 231 Prometheus) after rollout; if throttling exceeds ~10–15% under interactive load, raise `frontend.resources.limits.cpu` to `500m` (zero cost, still prevents runaway loops).

### 1.3 Zero-Downtime Rollout & Termination Sequence

With `replicas: 2`, `maxUnavailable: 0`, `maxSurge: 1`, `preStop: sleep 5`, `terminationGracePeriodSeconds: 30`, soft `podAntiAffinity`, and `PodDisruptionBudget (minAvailable: 1)`:

```text
T=0s   Argo CD / K8s starts replacement pod (maxSurge: 1 → 3 pods briefly)
       └─ startupProbe (tcpSocket :3000) + readinessProbe pass
T=R    Old pod enters Terminating:
       ├─ K8s removes old pod IP from EndpointSlice (asynchronous to Envoy / kube-proxy)
       └─ K8s runs preStop: /bin/sh -c "sleep 5" (old pod STILL accepts in-flight requests!)
T=R+5s Envoy & kube-proxy have finished draining routes away from old pod
       └─ K8s sends SIGTERM → Next.js standalone closes listener cleanly (exit 143)
T=R+30s Hard SIGKILL backstop if anything hangs
```

- **Why soft (`preferredDuringSchedulingIgnoredDuringExecution`) `podAntiAffinity` over hard (`required`)?**
  - In a 2-worker homelab (`k8s-worker-01`, `k8s-worker-02`), hard anti-affinity would block `maxSurge: 1` (a 3rd surge pod cannot land on a 3rd node!) and would keep the 2nd replica stuck `Pending` during a single-node maintenance drain. Soft anti-affinity spreads the 2 steady-state replicas across both workers while keeping `maxSurge: 1` and node drains unblocked.
- **Why guard `frontend-pdb.yaml` on `enabled && replicas > 1`?**
  - A `PodDisruptionBudget` with `minAvailable: 1` on a **1-replica** Deployment (`preprod` / `lab`) sets `ALLOWED DISRUPTIONS = 0`, which permanently blocks `kubectl drain`! Gating the template on `and .Values.frontend.podDisruptionBudget.enabled (gt (int .Values.frontend.replicas) 1)` eliminates that footgun.
- **Probe check (`tcpSocket` vs `httpGet`):**
  - `frontend-deployment.yaml` uses `tcpSocket` on `:3000` (comment notes rev 78 deadline pattern). Keeping `tcpSocket` avoids false readiness failures if middleware or upstream auth envs ever return `307`/`401` on `/`; if an HTTP readiness probe is desired later, add a dedicated unauthenticated `/api/healthz` route that returns `200 OK` without calling FastAPI.

### 1.4 Argo CD `v3.6.4` GitOps Alignment

Verified against [Argo CD v3.6 Helm docs](https://argo-cd.readthedocs.io/en/release-3.6/user-guide/helm/) and [Application Specification](https://argo-cd.readthedocs.io/en/release-3.6/user-guide/application-specification/):

1. **`migrate-job.yaml` (`PreSync`):**
   - Stable name `{{ include "piggies.fullname" . }}-migrate` (no `-{{ .Release.Revision }}`, which is always `1` under `helm template`).
   - Keep `helm.sh/hook-delete-policy: before-hook-creation,hook-succeeded,hook-failed` so Argo CD deletes and recreates the Job on every sync.
   - Omit `ttlSecondsAfterFinished` so the Kubernetes TTL controller cannot race Argo CD reading Job completion.
   - _Future preprod note:_ When `postgres.enabled=true`, `post-install` maps to `PostSync` in Argo CD. Before re-enabling preprod auto-sync on a blank namespace, convert preprod's migrate Job to a `Sync` wave (`postgres` wave `0`, `migrate` wave `1`, `backend`/`frontend` wave `2`).
2. **Pinned image overlay (`values.prod.image.yaml`):**
   - `stacks/k8s-ha/addons/argocd/apps/piggies-prod.yaml` references `values.prod.image.yaml` (now present on `main`, pinned to `1.43.0`). Always confirm the pinned tag matches live prod before the first Argo CD sync.
   - Never rely on `:latest` under Argo CD: Argo CD only triggers a Deployment rollout when the rendered pod spec changes (a new semver tag or digest in `values.prod.image.yaml`).
3. **Sync options & drift safety:**
   - `piggies-prod.yaml` already uses `CreateNamespace=false`, `ApplyOutOfSyncOnly=true`, and `PruneLast=true`, with `AppProject` `papita-apps` blocking automated syncs (`manualSync: true`).
   - Adding `backend.replicas: 2` in `values.public.yaml` reconciles live prod drift so the first Argo CD sync does not scale `backend` down.
   - Retire push-based prod Helm triggers (`.github/workflows/papita-helm-deploy.yml` / `deploy-helm.sh`) before cutting over so CI `helm upgrade` never fights Argo CD.

---

## Track 2 — Deep Research: CloudFront Edge Caching & Origin Offload

### 2.1 Inventory of Static Assets Currently Traversing the EC2 Relay

Audit of `Piggies-VetPharma-Track/modules/frontend/public/` reveals **55 files** (**50 active app assets** including `robots.txt` added in `#255` + **5 unused Next.js starter SVGs** at root: `file.svg`, `globe.svg`, `next.svg`, `vercel.svg`, `window.svg`) that currently miss CloudFront cache completely:

| Path Pattern            | Files in `public/`                                                                                                                                     | Current CloudFront Behavior                                               | Current Next.js `Cache-Control`                                                              |
| ----------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------- |
| `/_next/static/*`       | Content-hashed JS/CSS/chunks                                                                                                                           | Cached via `CachingOptimized` (**missing `Host` key**, forwards cookies!) | `public, max-age=31536000, immutable`                                                        |
| `/brand/*`              | 6 PNG logos & lockups (`lockup-horizontal*.png`, `wink-mark.png`, `icon-*.png`)                                                                        | **Uncached** (`default_cache_behavior` → `CachingDisabled`)               | `public, max-age=0, must-revalidate`                                                         |
| `/icons/*`              | 11 PNG/SVG app icons (`16px`–`512px`, `back-button.svg`)                                                                                               | **Uncached**                                                              | `public, max-age=0, must-revalidate`                                                         |
| `/manual/*`             | 28 JPG user-manual screenshots (desktop + mobile)                                                                                                      | **Uncached**                                                              | `public, max-age=0, must-revalidate`                                                         |
| `/swagger-ui/*`         | 3 large JS/CSS bundles (`swagger-ui-bundle.js`, preset, css)                                                                                           | **Uncached**                                                              | `public, max-age=0, must-revalidate`                                                         |
| `/favicon.ico`          | 1 root favicon                                                                                                                                         | **Uncached**                                                              | `public, max-age=0, must-revalidate`                                                         |
| `/apple-touch-icon.png` | 1 iOS touch icon                                                                                                                                       | **Uncached**                                                              | `public, max-age=0, must-revalidate`                                                         |
| `/robots.txt`           | 1 root `robots.txt` (`Disallow: /`, added in `#255` + allowed in `middleware.ts` so cookie-less CloudFront fetches return `200`, never `307 → /login`) | **Uncached**                                                              | `public, max-age=86400, s-maxage=604800, stale-while-revalidate=86400, stale-if-error=86400` |

Every uncached request today executes a full round-trip: `Browser → CloudFront → EC2 Relay (us-east-2) → Tailscale → Envoy Gateway (k8s-ha) → Next.js pod`, consuming Envoy's per-replica `180 req/min` rate-limit budget (`backend-traffic.yaml`) and relay bandwidth.

### 2.2 Why Neither Managed Policy (`CachingOptimized` / `UseOriginCacheControlHeaders`) Fits This Wildcard Edge

Verified against [CloudFront origin request policies](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/controlling-origin-requests.html), [Managed cache policies](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-cache-policies.html), and [Custom origins](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/RequestAndResponseBehaviorCustomOrigin.html):

1. **Cross-App Cache Poisoning with `CachingOptimized`:** `stacks/aws-edge/infra/cloudfront.tf` serves `aliases = [local.apex, "*.agroinversionesrbsas.com"]`. AWS Managed `CachingOptimized` (`658327ea-f89d-4fab-a63d-7e88639e58f6`) includes **no headers in the cache key**. If two apps share this wildcard distribution, whichever app gets fetched first for `/favicon.ico`, `/robots.txt`, `/icons/*`, or `/brand/*` poisons the cache for every other subdomain.
2. **Per-User Cache Fragmentation with `UseOriginCacheControlHeaders`:** AWS Managed `UseOriginCacheControlHeaders` (`83da9c7e-98b4-4e11-a168-04f0df8e2c65`) includes `Host`, **but also includes ALL cookies (`cookie_behavior = "all"`)** in the cache key — fragmenting the CloudFront cache per authenticated `vp_session` cookie and collapsing the cache hit ratio.
3. **Viewer `Host` Forwarding to Envoy:** Without `Host` in the cache policy (or an origin request policy), CloudFront sets `Host` to the origin hostname (`origin.agroinversionesrbsas.com`), breaking Envoy Gateway's `HTTPRoute` hostname routing (`piggies.agroinversionesrbsas.com`).
4. **Cookie Leakage on Static Misses:** The previous `/_next/static/*` behavior attached `origin_request_policy_id = local.cf_origin_allviewer` (`AllViewer`), forwarding the user's `vp_session` cookie on static asset misses unnecessarily.

### 2.3 Solution: `$0` Custom `Host`-Keyed CloudFront Cache Policy

Creating `aws_cloudfront_cache_policy.static_per_host` (`papita-edge-static-per-host`):

- **Cost & Quotas:** **$0** on standard pay-as-you-go CloudFront distributions ([CloudFront Quotas](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cloudfront-limits.html): up to **75 cache behaviors** per distribution and **20 custom cache policies** per AWS project; we use **9 / 75** behaviors and **1 / 20** custom policies).
  - _Invariant:_ Keep CloudFront on pay-as-you-go (already locked in `stacks/aws-edge/README.md`). CloudFront's flat-rate `Free` plan restricts distributions to 5 behaviors and disallows custom cache policies.
- **Policy Configuration:**
  - `headers_config`: `header_behavior = "whitelist"`, `items = ["Host"]` → partitions cache cleanly per subdomain **and** automatically forwards viewer `Host` to Envoy.
  - `cookies_config`: `cookie_behavior = "none"` → strips `vp_session` cookies from static origin fetches.
  - `query_strings_config`: `query_string_behavior = "none"` → prevents cache-busting query strings (`?foo=bar`) from bypassing edge cache.
  - `enable_accept_encoding_gzip = true`, `enable_accept_encoding_brotli = true`.
  - `min_ttl = 0`, `default_ttl = 86400`, `max_ttl = 31536000` → respects origin `Cache-Control` (so `/_next/static/*` caches 1 year `immutable`, `public/` assets cache 7 days at edge, and any error / `no-store` response is never forced into cache).
- **Origin verification & geo-blocking preserved:** `origin.custom_header` (`X-Origin-Verify`) and `geo_restriction` (`CO`, `US`) apply distribution-wide across all `ordered_cache_behavior` blocks automatically.

### 2.4 Origin `Cache-Control` Design (`modules/frontend/next.config.ts`)

Per [CloudFront Expiration Docs](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/Expiration.html), CloudFront natively honors **`max-age`**, **`s-maxage`**, **`stale-while-revalidate`**, and **`stale-if-error`**:

```text
Cache-Control: public, max-age=86400, s-maxage=604800, stale-while-revalidate=86400, stale-if-error=86400
```

| Directive                      | Meaning                                                                                                                      | Why This Value                                                                             |
| ------------------------------ | ---------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------ |
| `public`                       | Cacheable by shared CDN caches (CloudFront) and browsers                                                                     | Required for CDN storage of static assets                                                  |
| `max-age=86400`                | Browser caches for **1 day**                                                                                                 | Fast repeat loads; unhashed assets pick up updates within 24h without manual cache-busting |
| `s-maxage=604800`              | CloudFront edge caches for **7 days**                                                                                        | Cuts homelab origin hits for `/manual/*`, `/brand/*`, `/icons/*`, `/swagger-ui/*` by >99%  |
| `stale-while-revalidate=86400` | After 7 days, CloudFront serves cached object immediately while refreshing asynchronously in background                      | Eliminates tail-latency spikes on TTL expiry                                               |
| `stale-if-error=86400`         | If `k8s-ha` / EC2 relay returns `5xx` (e.g., during homelab reboot), CloudFront serves stale static assets for up to **24h** | Free resilience during maintenance windows                                                 |

- **Note on `securityHeaders`:** `next.config.ts` applies `securityHeaders` on `/:path*`; adding path-specific `Cache-Control` entries merges cleanly without replacing security headers, and `cf_security_headers` remains attached at CloudFront.
- **Note on `middleware.ts`:** `modules/frontend/src/middleware.ts` excludes `svg|png|jpg|jpeg|gif|webp` in its `matcher` and allows `/favicon`, `/swagger-ui`, and `/robots.txt` in `PUBLIC_PATHS`, so no auth redirect can ever be cached on these static paths.
- **Envoy static route alignment (`piggies-public-static.yaml`) — CRITICAL Gateway API `v1.3.0` Limit Caught in Audit:**
  - `stacks/k8s-ha/addons/edge/versions.env` pins **`GATEWAY_API_VERSION=v1.3.0`**, where `HTTPRouteRule.matches` enforces **`MaxItems=8`** (this cap was only raised to `64` in Gateway API `v1.5+`).
  - Putting all 13 matches into a single `spec.rules[0].matches` block **will be rejected by the Kubernetes API server** (`spec.rules[0].matches: Too many: 13: must have at most 8 items`).
  - **Required fix before applying:** Split `piggies-public-static.yaml` into **two rules** (both targeting `piggies-vetpharma-frontend:3000`, well within Gateway API's `16 rules × 8 matches` cap):
    - `rules[0]` (8 static asset matches): `/_next/`, `/favicon.ico`, `/apple-touch-icon.png`, `/robots.txt`, `/brand/`, `/icons/`, `/manual/`, `/swagger-ui/`
    - `rules[1]` (5 portal/auth BFF matches): `/login`, `/login/`, `/api/auth`, `/oidc/cognito-logout`, `/logged-out`

---

## PR Change Inventory

Changes are tracked in two open feature-branch PRs (not yet applied to AWS or `k8s-ha`):

### Repo A: `papita-terraform-proxmox-lab` (`feat/edge-static-caching-and-ha-plan`, PR `#140`)

| File                                                                | Status   | Notes                                                                                                                                          |
| ------------------------------------------------------------------- | -------- | ---------------------------------------------------------------------------------------------------------------------------------------------- |
| `stacks/aws-edge/infra/locals.tf`                                   | Modified | Added `cf_static_path_patterns` (8 static patterns); removed unused `cf_cache_optimized`                                                       |
| `stacks/aws-edge/infra/cloudfront.tf`                               | Modified | Added `aws_cloudfront_cache_policy.static_per_host` + `dynamic "ordered_cache_behavior"`                                                       |
| `stacks/k8s-ha/addons/edge/routes/piggies-public-static.yaml`       | Modified | Aligned static paths with CloudFront, split into 2 rules (`8` static + `5` portal/auth) to satisfy `GATEWAY_API_VERSION=v1.3.0` (`MaxItems=8`) |
| `docs/research/piggies-frontend-edge-caching-and-ha-action-plan.md` | Added    | This document                                                                                                                                  |

### Repo B: `Piggies-VetPharma-Track` (`feat/frontend-ha-and-static-cache`, PR `#255`)

| File                                                                | Status   | Notes                                                                                                                                                                      |
| ------------------------------------------------------------------- | -------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `modules/frontend/public/robots.txt`                                | Added    | Static `Disallow: /` so `/robots.txt` returns `200 OK` instead of redirecting to `/login`                                                                                  |
| `modules/frontend/src/middleware.ts`                                | Modified | Added `/robots.txt` to `PUBLIC_PATHS`                                                                                                                                      |
| `modules/frontend/next.config.ts`                                   | Modified | Added `publicAssetCacheHeaders` (`public, max-age=86400, s-maxage=604800, stale-while-revalidate=86400, stale-if-error=86400`) across all 7 unhashed public asset patterns |
| `deploy/helm/piggies-vetpharma/values.yaml`                         | Modified | Default Burstable `frontend.resources` + opt-in `podDisruptionBudget`                                                                                                      |
| `deploy/helm/piggies-vetpharma/values.public.yaml`                  | Modified | `frontend.replicas: 2`, `512Mi` limit, `NODE_OPTIONS="--max-old-space-size=384"`, PDB enabled, `backend.replicas: 2`                                                       |
| `deploy/helm/piggies-vetpharma/templates/frontend-deployment.yaml`  | Modified | `RollingUpdate (maxUnavailable: 0, maxSurge: 1)`, `terminationGracePeriodSeconds: 30`, `preStop: sleep 5`, soft `podAntiAffinity`                                          |
| `deploy/helm/piggies-vetpharma/templates/frontend-pdb.yaml`         | Added    | `policy/v1` `PodDisruptionBudget` gated on `enabled && replicas > 1`                                                                                                       |
| `modules/backend/tests/architecture/test_helm_values_invariants.py` | Modified | Added `values.public.yaml` HA/PDB invariant assertions                                                                                                                     |

**Local validations already passing:** `terraform fmt -check`, `terraform validate`, `helm lint --strict` (5 overlays), `npm run typecheck`, `npm run test:unit` (68/68), and `test_helm_values_invariants.py`.

---

## Refined Phased Implementation Action Plan

> **Guardrails:** Execute sequentially from a workstation with LAN/Tailscale access to `172.16.30.10:6443` and `AWS_PROFILE=Proxmox-AWS-Agent`. Keep each repo's changes in a clean branch cut from `main`.

### Phase 0 — Read-Only Cluster Pre-Flight Audit

1. Confirm live prod state, running image tags, replicas, and Argo CD Application state:
   ```bash
   export KUBECONFIG="$HOME/.kube/k8s-ha-admin.conf"
   kubectl -n argocd get applications.argoproj.io -o wide
   kubectl -n piggies-vetpharma get deploy,pdb,pods -o wide
   kubectl -n piggies-vetpharma get deploy piggies-vetpharma-backend piggies-vetpharma-frontend \
     -o jsonpath='{range .items[*]}{.metadata.name}{" replicas="}{.spec.replicas}{" image="}{.spec.template.spec.containers[0].image}{"\n"}{end}'
   ```
2. Verify worker allocatable capacity (`kubectl top nodes` / `kubectl describe nodes | grep -A5 Allocated`) has room for `+50m CPU / +128Mi RAM` (`+1` frontend replica) and confirm which live `kubectl` drifts remain vs. the chart.

### Phase 1 — Finalize & Release `Piggies-VetPharma-Track`

1. Cut a clean branch from `main` (do not commit onto `docs/migration-state-snapshot`).
2. Apply the two small refinements discovered in online research:
   - Append `, stale-if-error=86400` to `publicAssetCacheHeaders` in `modules/frontend/next.config.ts`.
   - Add `NODE_OPTIONS: "--max-old-space-size=384"` under `frontend.env` in `deploy/helm/piggies-vetpharma/values.public.yaml` (75% of the `512Mi` memory limit).
3. Create `deploy/helm/piggies-vetpharma/values.prod.image.yaml` pinned to the **exact live semver tag** verified in Phase 0:
   ```yaml
   backend:
     image:
       tag: "<LIVE_SEMVER_TAG>"
   frontend:
     image:
       tag: "<LIVE_SEMVER_TAG>"
   ```
4. Extend `modules/backend/tests/architecture/test_helm_values_invariants.py` to assert:
   - `values.prod.image.yaml` pins non-`latest` tags for `backend` and `frontend`.
   - `values.public.yaml` keeps `frontend.replicas >= 2` and `frontend.podDisruptionBudget.enabled == True`.
5. Run full local validation:
   - `pre-commit run helm-validate --all-files` (`helm lint --strict` + `kubeconform -strict`)
   - `cd modules/frontend && npm run lint && npm run typecheck && npm run test:unit && npm run build`
6. Merge PR to `main`, tag `vX.Y.Z` so `docker-release.yml` publishes the new frontend image (with updated `Cache-Control` headers) to GHCR, then open a release PR updating `values.prod.image.yaml` to `X.Y.Z`.

### Phase 2 — Argo CD Prod Adoption & Zero-Downtime Sync (`k8s-ha`)

1. **Disable push-based prod Helm triggers** (`.github/workflows/papita-helm-deploy.yml` / `deploy-helm.sh` dispatch from `docker-release.yml`) so CI `helm upgrade` cannot fight Argo CD; keep `.github/workflows/papita-helm.yml` (`use_fixture: true`) for PR validation and note the Argo CD prod flow in `deploy/helm/piggies-vetpharma/README.md.gotmpl`.
2. Ensure `piggies-prod` Application is applied:
   ```bash
   kubectl apply -f stacks/k8s-ha/addons/argocd/apps/piggies-prod.yaml
   ```
3. **Review Argo CD diff before syncing** (`argocd app diff piggies-prod` or UI):
   - Confirm `backend` stays at `2` replicas with zero Secret or DB mutations.
   - Confirm `frontend` diffs only expected changes (`replicas: 2`, `RollingUpdate`, `preStop`, `podAntiAffinity`, `resources`, `NODE_OPTIONS`, `PodDisruptionBudget`, new image tag).
   - Confirm `migrate` renders as `piggies-vetpharma-migrate` (`PreSync`, no TTL).
4. **Trigger manual sync** (`argocd app sync piggies-prod`) and verify:
   - Two `frontend` pods scheduled across **both worker nodes** (`kubectl -n piggies-vetpharma get pods -l app.kubernetes.io/component=frontend -o wide`).
   - `kubectl -n piggies-vetpharma get pdb` shows `ALLOWED DISRUPTIONS = 1`.
   - Confirm V8 heap ceiling inside one frontend pod (`~384 MiB`).
   - Confirm origin emits new `Cache-Control` headers on `/favicon.ico` and `/brand/lockup-horizontal.png`.

### Phase 3 — Envoy Static Route & CloudFront Edge Caching (`papita-terraform-proxmox-lab`)

1. Verify `stacks/aws-edge/infra/{cloudfront.tf,locals.tf}` and `stacks/k8s-ha/addons/edge/routes/piggies-public-static.yaml` (2-rule `8+5` split for `GATEWAY_API_VERSION=v1.3.0`) pass `terraform fmt -check`, `terraform validate`, and CI policy gates (Conftest / Checkov / Trivy).
2. **Apply the Envoy static route FIRST** (strictly additive while CloudFront is still `CachingDisabled` — applying CloudFront first would strip cookies on `/brand/*`, `/icons/*`, `/manual/*`, `/swagger-ui/*`, `/apple-touch-icon.png` and risk caching Cognito OIDC `302` redirects for 24h):
   ```bash
   ./stacks/k8s-ha/addons/edge/scripts/apply-piggies-static-route.sh
   kubectl -n piggies-vetpharma get httproute piggies-public-static \
     -o jsonpath='{.status.parents[*].conditions}'
   ```
   Confirm `Accepted: True` before proceeding.
3. Run `terraform plan` and `terraform apply` (or comment `terraformer apply` on PR `#140`) in `stacks/aws-edge/infra`:
   ```bash
   cd stacks/aws-edge/infra
   export AWS_PROFILE=Proxmox-AWS-Agent AWS_REGION=us-east-2
   eval "$(aws configure export-credentials --profile Proxmox-AWS-Agent --format env)"
   terraform plan -var-file=prod.tfvars   # expect: +1 aws_cloudfront_cache_policy, ~1 aws_cloudfront_distribution (in-place, 0 destroys)
   terraform apply -var-file=prod.tfvars
   ```
4. **Post-apply verification checklist:**
   - **Cache hits on static assets** (run twice; 2nd response must show HTTP `200`, `x-cache: Hit from cloudfront`, no `Set-Cookie`, and `cache-control: public, max-age=86400, s-maxage=604800, stale-while-revalidate=86400, stale-if-error=86400`):
     ```bash
     for p in /favicon.ico /apple-touch-icon.png /robots.txt /brand/lockup-horizontal.png /icons/icon-192.png /manual/dashboard.jpg; do
       echo "=== $p ==="
       curl -sI "https://piggies.agroinversionesrbsas.com${p}" | grep -iE '^(http|cache-control|x-cache|age|content-encoding|set-cookie)'
     done
     ```
   - **Dynamic auth/API routes remain uncached** (`x-cache: Miss from cloudfront`, `no-store`):
     ```bash
     curl -sI https://piggies.agroinversionesrbsas.com/login | grep -iE '^(http|cache-control|x-cache)'
     ```
   - **Rollout zero-downtime smoke test:** Trigger a rolling restart (`kubectl -n piggies-vetpharma rollout restart deploy/piggies-vetpharma-frontend`) while polling `https://piggies.agroinversionesrbsas.com/login` every 500 ms and confirm **0 non-200 responses**.
   - **Prometheus check (`k8s-monitor` CT 231):** Monitor `frontend` pod RSS vs. `512Mi` limit and CPU throttling (`container_cpu_cfs_throttled_periods_total`) over 24–48h.

### Phase 4 — Rollback Procedures

- **CloudFront & Envoy (reverse Phase 3 order):** Revert `stacks/aws-edge/infra/{cloudfront.tf,locals.tf}` and run `terraform apply` / `terraformer apply` **before** reverting `piggies-public-static.yaml` (in-place distribution update; `prevent_destroy = true` prevents recreation). If a bad redirect or stale asset was cached, run a free invalidation: `aws cloudfront create-invalidation --distribution-id <ID> --paths "/*"`.
- **Argo CD / Frontend:** `git revert` the `values.prod.image.yaml` or chart commit + manual sync in Argo CD UI (or `argocd app rollback piggies-prod`). If Argo CD must be detached temporarily, delete the `Application` with `--cascade=false` so live pods stay untouched.

---

## References

- [Amazon CloudFront — Control origin requests with a policy](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/controlling-origin-requests.html)
- [Amazon CloudFront — Request and response behavior for custom origins](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/RequestAndResponseBehaviorCustomOrigin.html)
- [Amazon CloudFront — Manage expiration (`s-maxage`, `stale-while-revalidate`, `stale-if-error`)](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/Expiration.html)
- [Amazon CloudFront — Understand cache policies](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cache-key-understand-cache-policy.html)
- [Amazon CloudFront — Quotas (75 behaviors / 20 custom cache policies)](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/cloudfront-limits.html)
- [Next.js — Self-hosting, caching & graceful shutdown](https://nextjs.org/docs/15/app/guides/self-hosting)
- [Red Hat Developer — Node.js 20+ memory management in cgroup v2 containers](https://developers.redhat.com/articles/2025/10/10/nodejs-20-memory-management-containers)
- [Argo CD v3.6 — Helm hooks & sync semantics](https://argo-cd.readthedocs.io/en/release-3.6/user-guide/helm/)
- [Argo CD v3.6 — Application Specification (`valueFiles`, `ApplyOutOfSyncOnly`, `PruneLast`)](https://argo-cd.readthedocs.io/en/release-3.6/user-guide/application-specification/)

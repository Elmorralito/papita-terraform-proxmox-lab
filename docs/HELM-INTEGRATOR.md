# Helm integrator (push model)

Remote Helm deploy for client app repos onto `k8s-ha`, without putting charts in Terraform state.

Related: [ARCHITECTURE-INTEGRATOR.md](./ARCHITECTURE-INTEGRATOR.md) (IaC Hybrid D), [ORCHESTRATOR.md](./ORCHESTRATOR.md) (shared Hatchet Lite), app design note in Piggies `docs/multi-repo-helm-deploy.md`.

## Boundary

| Repo                  | Owns                                                                                                              |
| --------------------- | ----------------------------------------------------------------------------------------------------------------- |
| This hub              | Cluster TF, deploy SA, `reusable-helm.yml`, `dispatch-helm-deploy.yml`, registries, **shared orchestrator addon** |
| Client (e.g. Piggies) | Chart under `deploy/helm/` (incl. app Hatchet workers), task/DAG code, GHCR images, **manual** deploy dispatch    |
| `misc-core` stack     | Postgres LXC (`172.16.20.10`) — app OLTP + isolated `hatchet` metadata DB                                         |

## Flow

```text
Client: workflow_dispatch papita-helm-deploy
        │ PAPITA_HUB_DISPATCH_TOKEN
        ▼
Hub: repository_dispatch papita-helm-upgrade
        │ Environment papita-lab-helm (approval)
        ▼
Hub: reusable-helm upgrade on papita-lab
        │ PAPITA_K8S_KUBECONFIG
        ▼
k8s-ha namespace (registry)  ·  CoreDNS → ingress VIP .50
```

Clients may call `reusable-helm` with `use_fixture: true` for **lint/template** only.

## Onboarding (client)

1. Chart at `deploy/helm/<name>` + `.papita/helm.yaml` (schema: `connectors/helm.schema.json`).
2. Hub registry entry in `connectors/helm.clients.registry.yaml`.
3. Copy `connectors/client-helm-caller.workflow.yml` → `.github/workflows/papita-helm.yml`.
4. Copy `connectors/client-helm-deploy.workflow.yml` → `.github/workflows/papita-helm-deploy.yml`.
5. Client secret `PAPITA_HUB_DISPATCH_TOKEN` (same as IaC) — also used by fixture lint to checkout hub `connectors/` (private repo). Optional alias: `PAPITA_HUB_READ_TOKEN`.
6. Client workflow must use `secrets: inherit` on the `reusable-helm` job (see `client-helm-caller.workflow.yml`).
7. Optional var `PAPITA_CLIENT_ID`.

## Hub bootstrap (once)

```bash
kubectl apply -f stacks/k8s-ha/addons/helm-deploy/rbac-piggies.yaml
# Merge CoreDNS hosts from coredns-piggies-hosts.yaml
```

Secrets/Environments: `PAPITA_K8S_KUBECONFIG`, Environment `papita-lab-helm` with reviewers.

## Postgres

Use **misc-core** (`stacks/misc-core`, VMID 230, `172.16.20.10`). Chart values reference a Secret / `DATABASE_URL`; do not install Postgres via Helm for lab MVP. The shared orchestrator uses a **separate** `hatchet` database on the same host ([ORCHESTRATOR.md](./ORCHESTRATOR.md)).

Receipt/PO PDF **payloads** leave Postgres once `stacks/app-object-storage` is applied and the app Secret sets `DOCUMENT_STORE_BACKEND=s3` (see that stack README and `Piggies-VetPharma-Track#178`). Metadata + `storage_key` + `sha256` stay in misc-core.

## Upgrade timing and smoke

- Live upgrades use `helm --wait --timeout 40m` (pre-upgrade **migrate** Job + cold GHCR image pulls on workers; 20m was insufficient when registry waits queued ~15–25m per image). The reusable job `timeout-minutes` is **60** so checkout/lint/rollout/smoke still fit after a full 40m wait.
- Consumer `gates.smoke_path` in `.papita/helm.yaml` is passed to `deploy/scripts/post-helm-smoke.sh` after rollouts when the script exists.
- Public **503** usually means ingress VIP `.50` has no healthy `ingress-nginx` endpoint (worker NotReady); in-cluster backend `/health/live` and LB probe with `Host:` should still pass once the controller pod is scheduled.

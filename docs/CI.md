# CI gates for papita-terraform-proxmox-lab

## Model

One orchestrator workflow drives **generic** actions over **changed stacks**
(not one-off jobs per spoke):

| Layer        | File                                 | Role                                                       |
| ------------ | ------------------------------------ | ---------------------------------------------------------- |
| Catalog      | `connectors/stacks.registry.yaml`    | Which roots exist, path triggers, fixture/live/apply flags |
| Resolver     | `.github/scripts/resolve_stacks.py`  | Diff → JSON matrices                                       |
| Orchestrator | `.github/workflows/terraform.yml`    | Wire detect → validate → plan → apply                      |
| Validate     | `.github/workflows/tf-validate.yml`  | `fmt` + schema + `terraform validate` (matrix)             |
| Plan         | `.github/workflows/tf-plan.yml`      | Fixture (ubuntu) + hub MinIO (papita-lab)                  |
| Live plan    | `.github/workflows/reusable-iac.yml` | MinIO + Proxmox spoke plan (matrix)                        |
| Apply        | `.github/workflows/tf-apply.yml`     | Main-only apply via reusable-iac (matrix)                  |

Cross-repo clients still use `connectors/clients.registry.yaml` + `dispatch-apply.yml`.

**Never apply on `pull_request`.** Plan exit code `2` (diff) is allowed; only errors fail the gate.

## PR → main (merge gate)

| Job              | Runner                      | Purpose                                          |
| ---------------- | --------------------------- | ------------------------------------------------ |
| `detect-stacks`  | `ubuntu-latest`             | Resolve matrices from git diff + stacks registry |
| `validate`       | `ubuntu-latest`             | Generic fmt/schema/validate for selected stacks  |
| `plan-fixture`   | `ubuntu-latest`             | Offline plans for selected fixture stacks        |
| `plan-hub`       | `[self-hosted, papita-lab]` | Hub MinIO plan when hub stack selected           |
| `plan-live`      | `[self-hosted, papita-lab]` | Live spoke plans (e.g. misc-core) when selected  |
| `terraform-gate` | `ubuntu-latest`             | Aggregate; also passes when no TF changes        |

### Required secrets (repo)

| Secret                                         | Used by                                   |
| ---------------------------------------------- | ----------------------------------------- |
| `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY`        | Hub + live plan/apply                     |
| `PROXMOX_VE_API_TOKEN` / `PROXMOX_VE_ENDPOINT` | Live plan/apply (`TF_VAR_*`)              |
| `PAPITA_CLIENT_READ_TOKEN`                     | `dispatch-apply` for private client repos |

### Branch protection

Prefer a **single** required check: **`terraform-gate`**.

(Older names `plan-misc-core-live` / `plan-examples-fixture` were removed.)

## Main / deploy

On **push to `main`/`master`**, for stacks with `apply_on_main: true` that match the diff:

1. Same validate + plan path as PR
2. `apply` → `tf-apply.yml` → `reusable-iac` (`command=apply`)

Today that is **misc-core** (see stacks registry). Concurrency does not cancel in-flight apply on main.

Manual / cross-repo: `gh workflow run dispatch-apply.yml -f client_id=misc-core -f command=plan|apply`

## Adding a stack

1. Add an entry under `connectors/stacks.registry.yaml` (`paths`, `fixture` / `live` / `apply_on_main`).
2. If live/apply: also register under `connectors/clients.registry.yaml` (`client_id`, guest fields).
3. No new workflow job is required — the matrix picks it up when paths change.

## Local parity

```bash
make fmt-check schema-check
make stacks-resolve          # show matrices for --all
TF_DATA_DIR=/tmp/tf-ci make consumer-plan smm-plan misc-core-plan

# Hub MinIO plan (needs Tailscale + .secrets/minio-tf.env):
set -a && source .secrets/minio-tf.env && set +a
cd envs/lab && cp backend.hcl.example backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform init -reconfigure -backend-config=backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform plan
```

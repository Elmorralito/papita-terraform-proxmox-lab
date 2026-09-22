# CI gates for papita-terraform-proxmox-lab

## Model

One orchestrator workflow drives **generic** actions over **changed stacks**
(not one-off jobs per spoke):

| Layer          | File                                     | Role                                                          |
| -------------- | ---------------------------------------- | ------------------------------------------------------------- |
| Catalog        | `connectors/stacks.registry.yaml`        | Which roots exist, path triggers, fixture/live/apply flags    |
| Resolver       | `.github/scripts/resolve_stacks.py`      | Diff → JSON matrices                                          |
| Orchestrator   | `.github/workflows/terraform.yml`        | Wire detect → validate → plan → policy → atlantis-plan → gate |
| Validate       | `.github/workflows/tf-validate.yml`      | `fmt` + schema + `terraform validate` (matrix)                |
| Plan           | `.github/workflows/tf-plan.yml`          | Fixture (ubuntu) + hub MinIO (papita-lab)                     |
| Live plan      | `.github/workflows/reusable-iac.yml`     | MinIO + Proxmox spoke plan (matrix)                           |
| Policy         | `.github/workflows/tf-policy.yml`        | OPA/Conftest + Checkov + Trivy                                |
| Sandbox        | `.github/workflows/tf-sandbox-apply.yml` | PR ephemeral apply+destroy (mandatory if opted in)            |
| Atlantis plan  | `.github/workflows/atlantis-plan.yml`    | GHA-native autoplan from `atlantis.yaml`                      |
| Atlantis apply | `.github/workflows/atlantis-apply.yml`   | Comment `atlantis apply` → deploy → merge → delete branch     |
| Merge no apply | same workflow                            | Comment `merge no apply` → merge only if no Terraform/IaC     |

Cross-repo clients still use `connectors/clients.registry.yaml` + `dispatch-apply.yml`.

**Production deploy / merge is not the GitHub Merge button.** After CI is green:

- Terraform / stacks: comment **`atlantis apply`** ([ATLANTIS.md](./ATLANTIS.md))
- Docs / CI / policy only: comment **`merge no apply`** (refuses if TF/IaC touched)

Plan exit code `2` (diff) is allowed; only errors fail the gate.
**Sandbox** apply on PR uses an isolated MinIO key, small disks, and always destroys — see [SANDBOX-PR-APPLY.md](./SANDBOX-PR-APPLY.md). Sandbox shares concurrency group `papita-lab-tf`.

## Job dependencies

```text
detect-stacks
    └─ validate          (only if tf=true)
           ├─ plan-fixture   (if fixture_count≠0; skipped if validate failed)
           ├─ plan-hub       (if hub_count≠0; skipped if validate failed)
           ├─ plan-live      (if live_count≠0; skipped if validate failed)
           ├─ sandbox-apply  (if sandbox_count≠0; skipped if validate failed)
           ├─ policy         (OPA/Checkov/Trivy; parallel with plans)
           └─ atlantis-plan  (GHA-native Atlantis autoplan; Dependabot exempt)
terraform-gate  ← always() aggregator (branch-protection check)

# Separate workflow (issue_comment on main):
atlantis apply     → authorize → apply live projects → merge PR → delete branch
merge no apply     → authorize → refuse if TF/IaC → merge PR → delete branch
```

| Downstream       | Runs when upstream…                            | Blocked when…                                 |
| ---------------- | ---------------------------------------------- | --------------------------------------------- |
| `plan-*`         | `validate` succeeded                           | `validate` failed/cancelled/skip              |
| `sandbox-apply`  | `validate` succeeded                           | `validate` failed/cancelled/skip              |
| `policy`         | `validate` succeeded                           | `validate` failed                             |
| `atlantis-plan`  | `validate` succeeded (not Dependabot)          | `validate` failed / Dependabot                |
| `terraform-gate` | always (reports verdict)                       | —                                             |
| `atlantis-apply` | PR comment `atlantis apply` / `merge no apply` | unauthorized / TF on no-apply / not mergeable |

## Job dependencies

```text
detect-stacks
    └─ validate          (only if tf=true)
           ├─ plan-fixture   (if fixture_count≠0; skipped if validate failed)
           ├─ plan-hub       (if hub_count≠0; skipped if validate failed)
           └─ plan-live      (if live_count≠0; skipped if validate failed)
                  ├─ sandbox-apply   (PR only; needs validate + plans OK; plan-live must succeed)
                  └─ apply           (main only; needs validate + plans OK)
terraform-gate  ← always() aggregator over the above (branch-protection check)
```

| Downstream       | Runs when upstream…                                              | Blocked when…                          |
| ---------------- | ---------------------------------------------------------------- | -------------------------------------- |
| `plan-*`         | `validate` succeeded (GHA `needs`; no `always()`)                | `validate` failed/cancelled/skip       |
| `sandbox-apply`  | validate success; fixture/hub success\|skipped; **live success** | any plan **failure**; live not success |
| `apply`          | validate success; each plan success\|skipped                     | any plan **failure**/cancelled         |
| `terraform-gate` | always (reports verdict)                                         | — (fails the check if ups failed)      |

Empty plan matrices → job `skipped` (OK). That is distinct from skip-after-upstream-failure.

## PR → main (merge gate)

| Job              | Runner                      | Purpose                                               |
| ---------------- | --------------------------- | ----------------------------------------------------- |
| `detect-stacks`  | `ubuntu-latest`             | Resolve matrices from git diff + stacks registry      |
| `validate`       | `ubuntu-latest`             | Generic fmt/schema/validate for selected stacks       |
| `plan-fixture`   | `ubuntu-latest`             | Offline plans for selected fixture stacks             |
| `plan-hub`       | `[self-hosted, papita-lab]` | Hub MinIO plan when hub stack selected                |
| `plan-live`      | `[self-hosted, papita-lab]` | Live spoke plans (e.g. misc-core) when selected       |
| `sandbox-apply`  | `[self-hosted, papita-lab]` | Mandatory ephemeral apply+destroy for opted-in stacks |
| `policy`         | `ubuntu-latest`             | Conftest (OPA) + Checkov + Trivy config               |
| `atlantis-plan`  | ubuntu / `papita-lab`       | Automatic Atlantis autoplan (`atlantis.yaml`)         |
| `terraform-gate` | `ubuntu-latest`             | Aggregate; also passes when no TF changes             |

### Required secrets (repo)

| Secret                                         | Used by                                   |
| ---------------------------------------------- | ----------------------------------------- |
| `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY`        | Hub + live plan/apply                     |
| `PROXMOX_VE_API_TOKEN` / `PROXMOX_VE_ENDPOINT` | Live plan/apply (`TF_VAR_*`)              |
| `PAPITA_CLIENT_READ_TOKEN`                     | `dispatch-apply` for private client repos |

### Branch protection

Prefer a **single** required check: **`terraform-gate`** (when branch protection is available).
**Block human merges** via ruleset when on GitHub Pro/public — see [ATLANTIS.md](./ATLANTIS.md#branch-protection--ruleset-block-ui-merges).
Private Free repos cannot enable rulesets; treat comment-only merge as policy until then.

## Deploy / merge

1. PR CI green (`terraform-gate`)
2. Comment on the PR:

   ```text
   atlantis apply
   ```

   or (non-Terraform only):

   ```text
   merge no apply
   ```

3. `atlantis-apply.yml` applies (when needed), merges, deletes the head branch.

Manual / cross-repo break-glass: `gh workflow run dispatch-apply.yml -f client_id=misc-core -f command=plan|apply`

## Adding a stack

1. Add an entry under `connectors/stacks.registry.yaml` (`paths`, `fixture` / `live`, optional `sandbox_apply_on_pr`).
2. If live: also register under `connectors/clients.registry.yaml` (`client_id`, guest fields).
3. Register the project in root `atlantis.yaml` (autoplan + applyable live workflow).
4. Put spoke intent in `.papita/iac.yaml` so Conftest policies under `policy/iac/` apply.
5. For PR sandbox: set `sandbox_apply_on_pr: true` and ensure the stack supports `sandbox_pr` / small-disk isolation. Details: [SANDBOX-PR-APPLY.md](./SANDBOX-PR-APPLY.md).

## Local parity

```bash
make fmt-check schema-check
make stacks-resolve          # show matrices for --all
TF_DATA_DIR=/tmp/tf-ci make misc-core-plan
/bin/bash .github/scripts/tf_policy_gate.sh   # needs network for Conftest download
python3 .github/scripts/atlantis_resolve.py --all --applyable-only --json

# Hub MinIO plan (needs Tailscale + .secrets/minio-tf.env):
set -a && source .secrets/minio-tf.env && set +a
cd envs/lab && cp backend.hcl.example backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform init -reconfigure -backend-config=backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform plan
```

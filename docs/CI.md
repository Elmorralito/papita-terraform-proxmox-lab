# CI gates for papita-terraform-proxmox-lab

## PR → main (merge gate)

Workflow: `.github/workflows/terraform.yml`

| Job                     | Runner                      | Purpose                                                            |
| ----------------------- | --------------------------- | ------------------------------------------------------------------ |
| `detect-tf-changes`     | `ubuntu-latest`             | Diff PR/push for added/modified/deleted `*.tf`                     |
| `fmt-validate`          | `ubuntu-latest`             | `terraform fmt -check`, hub `validate` (if `.tf` changed)          |
| `plan-examples-fixture` | `ubuntu-latest`             | Schema + fixture plans (consumer / smm / misc-core)                |
| `plan-hub-minio`        | `[self-hosted, papita-lab]` | Hub facts plan vs MinIO remote state                               |
| `plan-misc-core-live`   | `[self-hosted, papita-lab]` | misc-core live plan vs MinIO + Proxmox (manage=true)               |
| `terraform-gate`        | `ubuntu-latest`             | Passes when no `.tf` diff (jobs skipped) or all ran jobs succeeded |

Workflow-only PRs (e.g. Dependabot Actions bumps) still **trigger** the workflow when `.github/workflows/terraform.yml` or `reusable-iac.yml` changes, but validate/plan jobs are **skipped** unless the diff includes `*.tf`.

**Never applies** on `pull_request`. Plan exit code `2` (diff) is allowed; only errors fail the gate.

Live plan jobs (via `reusable-iac`) post a **sticky PR comment** with `terraform validate` + `terraform plan` output (success or failure). The comment step uses `if: always()`; the job still fails after commenting when validate/plan actually failed.

### Required secrets (repo)

| Secret                                  | Used by                                                             |
| --------------------------------------- | ------------------------------------------------------------------- |
| `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY` | Hub + misc-core live plan/apply                                     |
| `PROXMOX_VE_API_TOKEN`                  | misc-core live plan/apply (`TF_VAR_proxmox_api_token`)              |
| `PROXMOX_VE_ENDPOINT`                   | misc-core live plan/apply (`TF_VAR_proxmox_endpoint`)               |
| `PAPITA_CLIENT_READ_TOKEN`              | `dispatch-apply` reading private client repos (optional for in-hub) |

MCP Proxmox tokens stay in `~/.cursor/mcp.json` — **not** interchangeable with Terraform secrets.

### Branch protection (enable in GitHub)

Require these status checks on `main` (names must match job `name:`):

1. `fmt-validate`
2. `plan-examples-fixture`
3. `plan-hub-minio`
4. `plan-misc-core-live`

Require branches to be up to date before merging (recommended).

**Note:** Classic branch protection and repository rulesets need **GitHub Pro** (or a public repo) on private repositories. Until then, treat the checks as a manual merge checklist — Actions still runs them on PRs.

## Main / deploy (misc-core)

On **push to `main`/`master`**, when paths touch misc-core / `lxc-guest` / registry / related workflows:

1. `plan-misc-core-live` — live plan (same as PR)
2. `apply-misc-core` — `terraform apply` of that plan on `[self-hosted, papita-lab]`

Registry source of truth: `connectors/clients.registry.yaml` → `misc-core` (`ostemplate`, `apply_manage`, paths).

Concurrency: in-flight **apply is not cancelled** (`cancel-in-progress` only for PRs).

Manual / cross-repo: `gh workflow run dispatch-apply.yml -f client_id=misc-core -f command=plan|apply`

## Local parity

```bash
make fmt-check schema-check
TF_DATA_DIR=/tmp/tf-ci make consumer-plan smm-plan misc-core-plan

# Hub MinIO plan (needs Tailscale + .secrets/minio-tf.env):
set -a && source .secrets/minio-tf.env && set +a
cd envs/lab && cp backend.hcl.example backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform init -reconfigure -backend-config=backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform plan
```

Open a draft PR that touches a `.tf` path to exercise Actions; required checks appear after the first successful run.

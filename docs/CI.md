# CI gates for papita-terraform-proxmox-lab

## PR → main (merge gate)

Workflow: `.github/workflows/terraform.yml`

| Job                     | Runner                      | Purpose                                    |
| ----------------------- | --------------------------- | ------------------------------------------ |
| `fmt-validate`          | `ubuntu-latest`             | `terraform fmt -check`, hub `validate`     |
| `plan-examples-fixture` | `ubuntu-latest`             | Schema + fixture plans for example clients |
| `plan-hub-minio`        | `[self-hosted, papita-lab]` | Real plan against MinIO remote state       |

**Never applies** on `pull_request`. Plan exit code `2` (diff) is allowed; only errors fail the gate.

### Required secrets (repo)

| Secret                                  | Used by                                                                              |
| --------------------------------------- | ------------------------------------------------------------------------------------ |
| `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY` | `plan-hub-minio`                                                                     |
| `PROXMOX_VE_*`                          | Reserved for future apply-on-main / managed guests (not required for hub facts plan) |

MCP Proxmox tokens stay in `~/.cursor/mcp.json` — **not** interchangeable with Terraform secrets.

### Branch protection (enable in GitHub)

Require these status checks on `main` (names must match job `name:`):

1. `fmt-validate`
2. `plan-examples-fixture`
3. `plan-hub-minio`

Require branches to be up to date before merging (recommended).

**Note:** Classic branch protection and repository rulesets need **GitHub Pro** (or a public repo) on private repositories. Until then, treat the three checks as a manual merge checklist — Actions still runs them on PRs.

## Main / deploy

Cluster **apply** is not enabled in this workflow yet. When ready, add a separate job or workflow that:

- runs only on `push` to `main` (or `workflow_dispatch`)
- uses `[self-hosted, papita-lab]`
- uses Environment protection (e.g. `papita-lab-apply`) with reviewers
- never runs on `pull_request`

## Local parity

```bash
make fmt-check schema-check
# Prefer clean TF_DATA_DIR if a prior MinIO init left backend state in .terraform/
TF_DATA_DIR=/tmp/tf-ci make consumer-plan smm-plan
# Hub MinIO plan (needs Tailscale + .secrets/minio-tf.env):
set -a && source .secrets/minio-tf.env && set +a
cd envs/lab && cp backend.hcl.example backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform init -reconfigure -backend-config=backend.hcl
TF_DATA_DIR=/tmp/tf-hub terraform plan
```

Open a draft PR that touches a `.tf` path to exercise Actions; required checks appear after the first successful run.

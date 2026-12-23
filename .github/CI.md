# Continuous integration

GitHub Actions and local hooks for **papita-terraform-proxmox-lab**.

| Constant        | Value                                                             |
| --------------- | ----------------------------------------------------------------- |
| Python          | 3.14.7 (`.python-version`)                                        |
| Package manager | [uv](https://docs.astral.sh/uv/) (`uv.lock` committed)            |
| Role of Python  | Tooling only (`pre-commit`); no application package               |
| Terraform root  | `envs/lab` (facts module + spoke outputs; no Proxmox apply in CI) |

**Related:** [`.pre-commit-config.yaml`](../.pre-commit-config.yaml) · [`docs/INTEGRATION.md`](../docs/INTEGRATION.md) · [`docs/STATE.md`](../docs/STATE.md)

## Workflows

| Workflow              | File                     | When                                                             | Purpose                                                                                        |
| --------------------- | ------------------------ | ---------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- |
| Terraform             | `terraform.yml`          | PR + push when `*.tf`, lockfile, policy, or IaC workflows change | fmt / validate / plan + FOSS policy + Atlantis autoplan                                        |
| Atlantis autoplan     | `atlantis-plan.yml`      | Called from `terraform.yml`                                      | GHA-native `atlantis plan` from `atlantis.yaml`                                                |
| Atlantis apply        | `atlantis-apply.yml`     | PR comment `terraformer apply` (alias `atlantis apply`)          | Merge PR → apply live stacks on main → delete branch ([docs/ATLANTIS.md](../docs/ATLANTIS.md)) |
| Merge no apply        | `atlantis-apply.yml`     | PR comment `merge no apply`                                      | Merge only if no Terraform/IaC ([docs/ATLANTIS.md](../docs/ATLANTIS.md))                       |
| Policy (FOSS)         | `tf-policy.yml`          | Called from `terraform.yml`                                      | OPA/Conftest + Checkov + Trivy (replaces sandbox apply)                                        |
| Sandbox cleanup       | `tf-sandbox-cleanup.yml` | **Manual** `workflow_dispatch` only                              | Break-glass destroy for leftover PR sandboxes                                                  |
| Code Quality Control  | `quality-control.yml`    | PR + push `main` (skips `docs/**`); Mon 07:00 UTC                | pre-commit (terraform + ShellCheck + secrets + apply-comment parser) via uv                    |
| Secret Scan           | `gitleaks.yml`           | **Disabled** (manual `workflow_dispatch` only)                   | Full-history secrets                                                                           |
| Supply Chain Check    | `supply-chain-check.yml` | Deps/workflow paths; Mon 08:00 UTC                               | `uv lock --check` + metadata + `pip-audit`                                                     |
| CodeQL Actions        | `codeql.yml`             | **Disabled** (manual `workflow_dispatch` only)                   | Actions workflow SAST                                                                          |
| Trivy Security Scan   | `trivy.yml`              | **Disabled** (manual `workflow_dispatch` only)                   | Filesystem CVE + misconfig SARIF                                                               |
| Bash Security         | `bash-security.yml`      | PR on `.github/scripts/**`                                       | ShellCheck security codes + Semgrep                                                            |
| Branch sync with main | `branch-sync.yml`        | All PRs                                                          | Fail if head is behind `origin/main`                                                           |

After every successful `-out=tfplan`, CI runs [`.github/scripts/tfplan_apply_dry_run.sh`](scripts/tfplan_apply_dry_run.sh) (native analogue of [Atmos `apply --dry-run`](https://atmos.tools/cli/commands/terraform/apply)): assert the planfile is readable via `terraform show -json`, scan planned guest tags for Proxmox-safe charset, print the exact `terraform apply … tfplan` that would run — **no provider mutations**. PR merge confidence: **plan + dry-run + FOSS policy** ([policy/README.md](../policy/README.md)). Ephemeral sandbox apply is superseded ([docs/SANDBOX-PR-APPLY.md](../docs/SANDBOX-PR-APPLY.md)). **Do not use the GitHub Merge button.** After CI is green: comment **`terraformer apply`** or **`atlantis apply`** (Terraform/deploy) or **`merge no apply`** (docs/CI/policy only). Use `atlantis apply` until the apply workflow on `main` accepts `terraformer apply` — [docs/ATLANTIS.md](../docs/ATLANTIS.md). Cross-repo break-glass remains `dispatch-apply.yml`.

Gitleaks, CodeQL, and Trivy are temporarily disabled because Code Scanning / required Action permissions may be unavailable on the current GitHub plan. Re-enable their `pull_request` / `push` / `schedule` triggers when those features are available.

**Not skippable via label:** Bash Security, Supply Chain, Branch sync, Terraform.

**Skippable:** `skip-quality` on a PR skips Code Quality Control (takes effect on the next `opened`/`synchronize`/`reopened` event; label changes alone no longer re-trigger QC).

## Local

```bash
uv sync
uv run pre-commit install
uv run pre-commit run --all-files
make fmt validate
/bin/bash .github/scripts/supply_chain_check.sh
/bin/bash .github/scripts/tf_policy_gate.sh
# after a local terraform plan -out=tfplan:
# /bin/bash .github/scripts/tfplan_apply_dry_run.sh tfplan
git fetch origin main
/bin/bash .github/scripts/branch_sync_check.sh
```

## Toolchain pins

| Component      | Pin                                                                           |
| -------------- | ----------------------------------------------------------------------------- |
| Python         | 3.14.7 (`.python-version`; CI via `actions/setup-python`)                     |
| uv             | `astral-sh/setup-uv@v7`                                                       |
| Terraform (CI) | 1.11.4 (`hashicorp/setup-terraform@v4`)                                       |
| checkout       | `actions/checkout@v7`                                                         |
| Gitleaks       | `gitleaks/gitleaks-action` SHA-pinned v3                                      |
| CodeQL / SARIF | `github/codeql-action` SHA-pinned                                             |
| Trivy          | `aquasecurity/trivy-action` SHA-pinned v0.36.0                                |
| Conftest/OPA   | `0.70.1` (downloaded in `tf_policy_gate.sh`)                                  |
| Checkov        | `bridgecrewio/checkov-action` SHA-pinned v12 (soft-fail; stacks/modules/envs) |

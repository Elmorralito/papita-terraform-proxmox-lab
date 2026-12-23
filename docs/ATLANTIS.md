# Atlantis (GHA-native)

> **Default-branch requirement:** `issue_comment` workflows only run from `main`. `.github/workflows/atlantis-apply.yml` must exist there or comments are ignored (no Actions run).

This lab uses **GitHub Actions** to emulate Atlantis plan/apply — no long-running
Atlantis server required. Config lives in root [`atlantis.yaml`](../atlantis.yaml).

| Piece                | Role                                                                                                  |
| -------------------- | ----------------------------------------------------------------------------------------------------- |
| `atlantis-plan.yml`  | Automatic plan on PR / TF path changes                                                                |
| `atlantis-apply.yml` | Comment-driven **merge authority** (`terraformer apply`, `atlantis apply` alias, or `merge no apply`) |
| `terraform.yml`      | Validate / plan / policy gate only (no apply on main)                                                 |

## Merge policy (required)

**Do not use the GitHub “Merge” button.** PRs merge only via PR comment (workflow on `main`):

| Comment (exact, start of line) | When to use                                   | What happens                                          |
| ------------------------------ | --------------------------------------------- | ----------------------------------------------------- |
| `terraformer apply`            | PR touches Terraform / deployable stacks      | Merge → apply live projects on `main` → delete branch |
| `atlantis apply`               | Temporary alias of `terraformer apply`        | Same as `terraformer apply` (drop later)              |
| `merge no apply`               | Docs / CI / policy / tooling only (no TF/IaC) | Merge → delete branch (refuses if TF/IaC touched)     |

The apply workflow filename stays `atlantis-apply.yml` during this transition.
`issue_comment` runs only from `main`, so `terraformer apply` is accepted only
after this change is on `main`.

`merge no apply` is **blocked** when the PR diff matches any Atlantis project (hub or live)
or raw Terraform/IaC paths (`*.tf`, `modules/`, `envs/`, `stacks/*/infra`, `.papita/iac.yaml`, …).
Use `terraformer apply` (or the `atlantis apply` alias) for those PRs instead.

`*.tftpl` files (cloud-init and other `templatefile` inputs) are in that raw set when they
live under `modules/` or `stacks/*/infra`. They also trigger `terraform.yml`, but they do
**not** set `tf=true` and they do **not** match Atlantis `when_modified` (`*.tf` only).
`terraform-gate` goes green with no plan, and `terraformer apply` merges without selecting
`k8s-ha`, `k8s-monitor`, `misc-core`, or `aws-edge`. Running guests, piggies, and Cognito
are left in place. A later PR that changes `.tf` is what plans and applies those stacks.

Configure branch protection / rulesets so humans cannot merge to `main` (see below).

## Deploy a stack (operators)

1. Open a PR; wait for **`terraform-gate`** (and friends) to go green.
2. Comment on the PR (exact, start of line). Use `atlantis apply` until
   `atlantis-apply.yml` on `main` accepts `terraformer apply`:

   ```text
   terraformer apply
   ```

   ```text
   atlantis apply
   ```

3. Workflow will:
   - Ack immediately (🚀 on the comment + reply with the Actions run URL)
   - Authorize commenter (`OWNER` / `MEMBER` / `COLLABORATOR` only; no forks)
   - **Wait until all PR CI checks finish green** (excludes `atlantis-apply` itself;
     `terraformer apply` hard-requires `terraform-gate` success; `merge no apply`
     requires it only when the terraform workflow ran — docs/CI/Helm-only PRs may
     omit the gate when path filters skip `terraform.yml`; up to 30m)
   - Merge the PR into `main`/`master` and delete the head branch
   - Apply matching **live** projects from `atlantis.yaml` on `[self-hosted, papita-lab]`
     against the **merged tip of `main`** (not the deleted PR head)

If apply fails after merge, the code is already on `main` — fix via `dispatch-apply.yml`
or a follow-up PR (the failure comment links the Actions run).

## Merge without deploy (non-Terraform)

1. PR CI green. Prefer a green **`terraform-gate`** when the terraform workflow ran;
   docs/CI/Helm-only PRs may have no gate if `terraform.yml` path filters skipped it —
   then quality/supply-chain (and friends) must still be green.
2. Comment:

   ```text
   merge no apply
   ```

3. Workflow acks, waits for CI, refuses if Terraform/IaC is in the diff, then merges and deletes the branch.
   Note: `atlantis-apply.yml` runs from **`main`** — gate-policy fixes only apply after that file is on `main`.

Hub project (`hub-lab`) is **plan-only** (no live guest apply). Live spokes today:
`misc-core`, `k8s-ha`, `k8s-monitor`. TrueNAS (`truenas`) is also applyable via
`terraformer apply` on `papita-lab`.
Cross-repo clients still use `dispatch-apply.yml`.

For `k8s-ha`, migrate any local `terraform.tfstate` into the S3 state bucket
(`clients/k8s-ha/lab/terraform.tfstate`) before the first `terraformer apply` if guests
already exist — see `stacks/k8s-ha/README.md`.

## Local check

```bash
python3 -m pip install --user pyyaml
python3 .github/scripts/atlantis_resolve.py --all --json
python3 .github/scripts/atlantis_resolve.py --all --applyable-only --json
```

## Secrets

Same as live plan/apply: `AWS_TF_STATE_*` (GitHub Environment `papita-tf-state`), `PROXMOX_VE_*` on the self-hosted runner jobs. TrueNAS PR plans use `papita-tf-state` so they receive the existing S3 keys. `TRUENAS_API_KEY` is a repository secret. Optional overrides: `TRUENAS_ENDPOINT`, `TRUENAS_NFS_HOSTS`, and `TRUENAS_NFS_DIRECT_HOSTS`; otherwise CI reads the TrueNAS host, PVE NFS client IPs, and K8s worker direct-mount IPs from `modules/cluster-facts`.

For **snippet upload** (`proxmox_virtual_environment_file` / cloud-init on shared NFS),
`bpg/proxmox` needs SSH to the upload node (`root@192.0.2.10`). Live apply fails closed
unless one of these is available to the runner user:

| Source                          | How                                                                                    |
| ------------------------------- | -------------------------------------------------------------------------------------- |
| Repo secrets (preferred for CI) | `PROXMOX_SSH_PRIVATE_KEY` (PEM) + `PROXMOX_SSH_PUBLIC_KEY`                             |
| Readable files on the runner    | `~/.ssh/id_ed25519` (+ `.pub`) owned by the **runner** user (not `root:root` mode 600) |

Missing private key previously looked like: `ssh: unable to authenticate … attempted methods [none password]`.

If `gh pr merge` is blocked by branch protection for `GITHUB_TOKEN`, allow the
GitHub Actions app to bypass / merge (ruleset below) or use a classic PAT with
`repo` scope as a follow-up.

## Branch protection / ruleset (block UI merges)

**Goal:** humans cannot use the GitHub Merge button; only `atlantis-apply.yml` merges via comment.

### GitHub Free + private repo limitation

Classic **branch protection** and **rulesets** require GitHub Pro (or a public repo) for private
repositories. This lab is private on Free — the REST APIs return 403
(`Upgrade to GitHub Pro or make this repository public`). Until Pro/public:

- Treat comment-only merge as **policy** (docs + PR template).
- Prefer not clicking Merge in the UI; use `terraformer apply` / `atlantis apply` / `merge no apply`.
- Optional break-glass: repo admin still can merge from the UI.

### When Pro / public is available

Prefer a **repository ruleset** on `main` that:

1. Requires a pull request before merging.
2. Requires status check **`terraform-gate`**.
3. Restricts who can push/merge so only **GitHub Actions** (plus admins for break-glass) can merge.
4. Allows the Actions app used by `atlantis-apply.yml` to complete merges.

```bash
gh api "repos/OWNER/REPO/rulesets"
# Or: Settings → Rules → Rulesets in the GitHub UI
```

## Optional: real Atlantis server

You can still point a self-hosted [runatlantis/atlantis](https://www.runatlantis.io/)
instance at this repo and reuse `atlantis.yaml`. Until then, the comment-driven
GHA workflow is the apply / merge path.

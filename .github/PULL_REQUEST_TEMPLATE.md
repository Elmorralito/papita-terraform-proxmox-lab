<!--
Title: Conventional Commits, e.g. feat(lab): add spoke contract output
Never paste secrets, tokens, passwords, private keys, or credentialed connection strings.
Name env *variables* only (e.g. AWS_ACCESS_KEY_ID, PROXMOX_VE_API_TOKEN) — never their values.
-->

**Branch:** `<!-- branch -->` · **Base:** `main`

## Summary

<!-- 2–4 sentences: why this change exists and what shipped. -->

## Out of scope

- <!-- deferred work, non-goals -->

## Changes

<!-- Group by area (modules / envs / stacks / docs / CI / tooling). -->

## Checks already run

- [ ] `make fmt validate` (or note not run)
- [ ] `uv run pre-commit run --all-files` (or note not run)
- [ ] `/bin/bash .github/scripts/supply_chain_check.sh` if deps changed

## QA / test plan

- [ ] <!-- remaining verification -->
- [ ] Policy gate green (OPA/Checkov/Trivy) — [policy/README.md](../policy/README.md)
- [ ] After review: comment **`terraformer apply`** or **`atlantis apply`** (Terraform/deploy) or **`merge no apply`** (docs/CI/policy only) — use `atlantis apply` until the apply workflow on `main` accepts `terraformer apply` — never use the GitHub Merge button — [docs/ATLANTIS.md](../docs/ATLANTIS.md)

## Risks

- <!-- breaking schema, invariants, follow-ups — or None identified -->

## References

- <!-- issue IDs, docs/INTEGRATION.md, docs/STATE.md -->

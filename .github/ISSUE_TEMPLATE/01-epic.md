---
name: Epic
about: Multi-issue epic with phases, sub-issues, and acceptance criteria.
title: "feat: [EPIC][lab] Title in sentence case"
labels: ["enhancement"]
---

<!--
Title: feat|ops|fix|ci: [EPIC][{area}] {Sentence case}
Areas: lab | modules | state | ci | docs | consumers
Never paste secrets (backend.hcl, tfvars, API tokens).
-->

**Area:** lab / modules / state / ci / docs / consumers

## Summary

<!-- One paragraph: what, why, MVP boundary. -->

## Canonical documentation

| Document              | Role                         |
| --------------------- | ---------------------------- |
| `docs/INTEGRATION.md` | Spoke contracts / MCP notes  |
| `docs/STATE.md`       | Backend / state migration    |
| `.github/CI.md`       | CI workflows and local hooks |

## Prerequisites

- [ ] <!-- Blocked by issue #NN -->

## MVP scope

<!-- Capability list. Call out deferred work. -->

## Architecture

```text
modules/cluster-facts (facts only)
  → envs/lab (spoke_contract outputs + remote state)
    → stacks/misc-core (in-hub stack) or external client remote-state consumer
```

- Guests are not managed in this MVP (inventory facts only).
- No Proxmox apply / credentials in CI.

## Sub-issues

- [ ] <!-- title #NN -->

## Epic acceptance criteria

- [ ] <!-- Measurable done condition -->
- [ ] CI green (`terraform` + `quality-control` as applicable)

## Out of scope

- Node bootstrap / HA / NFS attach (see `papita-proxmox-lab`)
- Live Proxmox apply from GitHub Actions

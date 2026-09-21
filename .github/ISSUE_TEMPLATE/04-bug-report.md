---
name: Bug report
about: Something broken in Terraform modules, CI, or docs
title: "fix: [lab] Short bug title"
labels: ["bug"]
---

<!-- Never paste secrets, tokens, or credentialed connection strings. -->

**Related requirement (if any):** <!-- #NN / none -->

## Summary

<!-- What is broken and operator impact. -->

## To reproduce

1. <!-- -->
2. <!-- -->

## Expected

<!-- -->

## Actual

<!-- -->

## Environment

| Item            | Value                                      |
| --------------- | ------------------------------------------ |
| Branch / commit | <!-- -->                                   |
| Runtime         | `make` / `uv run` / CI                     |
| Backend         | local / MinIO S3 (name vars only, no keys) |

## Logs / evidence

<!-- Redact secrets. Prefer paths + error types. -->

## Acceptance criteria

- [ ] Bug no longer reproduces under steps above
- [ ] Regression coverage added when practical (hook, workflow, or doc)

## References

- <!-- Related issues / files -->

# Contributing

1. Never commit credentials, `.env*`, `*.tfvars`, `*.tfstate*`, `*.pem`, `*.key`, or `.secrets/`.
2. Run `pre-commit run --all-files` and `terraform fmt -check -recursive` before opening a PR.
3. Pull requests must never route untrusted code to self-hosted runners; use fixture mode (`ubuntu-latest`) for PR validation.
4. Use Conventional Commits (`feat:`, `fix:`, `ops:`, `ci:`, `docs:`, `chore:`).

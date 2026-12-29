# Security Policy

## Reporting a Vulnerability

Please **do not** open public GitHub issues for security vulnerabilities or suspected secret exposures.

Report security issues privately via **GitHub Security Advisories** (**Security → Advisories → Report a vulnerability**) on `Elmorralito/papita-terraform-proxmox-lab`.

## Security Practices

- Secrets, API tokens, SSH keys, `.tfstate*`, `.tfvars`, and `.secrets/` are excluded from version control and injected exclusively via protected GitHub Environments or external secret managers.
- Pull request workflows run on GitHub-hosted `ubuntu-latest` runners only; self-hosted runners are restricted to protected post-merge / manual dispatch environments.

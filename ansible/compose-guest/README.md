# Compose guest OS baseline

Ansible owns the guest OS baseline. Detect with `--check --diff`; apply only in an
approved window.

T16: `--check` on a clean guest must report `changed=0`. The golden template
must write the same pretty-printed `/etc/docker/daemon.json` as this playbook.
T17: after a hand edit, `--check --diff` must report the drift.

The baseline also generates `en_US.UTF-8`, installs a pinned
`prometheus-node-exporter` (`:9100`, scraped by CT-MON through the security groups)
and `papita-ssm-sync`.

## Connection

Guest firewalls drop inbound SSH, so the playbook reaches guests through `pct exec`
on the PVE node (`community.proxmox.proxmox_pct_remote`, needs `paramiko`). See
`inventory.ini.example`.

```bash
ansible-galaxy collection install community.proxmox
ansible-playbook -i inventory.ini ansible/compose-guest/baseline.yml --check --diff
# Non-disruptive drift remediation (skips Docker runtime/daemon restarts):
ansible-playbook -i inventory.ini ansible/compose-guest/baseline.yml --tags safe_heal
# Release-tagged rollout (stamps /etc/papita/baseline-release.json):
ansible-playbook -i inventory.ini ansible/compose-guest/baseline.yml \
  -e papita_baseline_release=ansible-v0.1.0 -e papita_baseline_sha=<commit-sha>
```

Tasks are split into `safe_heal` (non-disruptive locale, `papita-ssm-sync`,
`prometheus-node-exporter`, compose plugin link, release stamp) and `docker_runtime`
(`docker.io`, `daemon.json`, `Restart docker` — manual approval only).

It does not set PVE `keyctl`; that stays a root action on the node after Terraform
create.

## CD Release-to-Deploy Flow

1. Merging changes under `ansible/**` to `main` triggers `.github/workflows/ansible-release.yml`, which cuts the next `ansible-vX.Y.Z` tag and dispatches `.github/workflows/ansible-release-deploy.yml`.
2. `ansible-release-deploy.yml` runs `--check --diff` (`prod`), pauses for manual approval on the `prod-apply` Environment, then applies Wave 1 (`smm`) and Wave 2 (`piggies-prod`) and updates `vars.ANSIBLE_ACTIVE_TAG` when `ANSIBLE_VARS_TOKEN` is configured.
3. App releases (`vX.Y.Z`) in `Piggies-VetPharma-Track` dispatch `.github/workflows/compose-preflight.yml` (`papita-compose-preflight`) for a read-only `--check --diff --tags safe_heal` verification against `ANSIBLE_ACTIVE_TAG`.
4. `.github/workflows/ansible-drift.yml` runs every 4 hours against `ANSIBLE_ACTIVE_TAG`. Manual `workflow_dispatch` on `ansible-release-deploy.yml` remains available for rollbacks or targeted `--limit` runs.

## Required GitHub Actions Variables & Secrets

Configure these on `papita-terraform-proxmox-lab` (and `prod` Environment) before
enabling `.github/workflows/ansible-release.yml`, `ansible-release-deploy.yml`, and `ansible-drift.yml`:

| Name                        | Kind     | Purpose                                                                                                     |
| --------------------------- | -------- | ----------------------------------------------------------------------------------------------------------- |
| `PVE_API_URL`               | Variable | Proxmox API endpoint (`https://<pve-host>:8006`)                                                            |
| `PVE_API_USER`              | Variable | Read-only inventory user (e.g. `ansible-inv@pve`)                                                           |
| `PVE_API_TOKEN_ID`          | Secret   | Token ID with `VM.Audit` only                                                                               |
| `PVE_API_TOKEN_SECRET`      | Secret   | Token secret for dynamic inventory                                                                          |
| `ANSIBLE_PVE_SSH_KEY`       | Secret   | SSH private key for `pct exec` on PVE hosts                                                                 |
| `ANSIBLE_PVE_KNOWN_HOSTS`   | Secret   | Pinned `known_hosts` lines for PVE hosts (`StrictHostKeyChecking=yes`)                                      |
| `ANSIBLE_ACTIVE_TAG`        | Variable | Pinned active baseline release tag (`ansible-vX.Y.Z`) used by `ansible-drift.yml` & `compose-preflight.yml` |
| `ANSIBLE_VARS_TOKEN`        | Secret   | Optional fine-grained PAT (`Variables: Read and write`) to auto-update `ANSIBLE_ACTIVE_TAG` after apply     |
| `ANSIBLE_AUTO_HEAL_ENABLED` | Variable | Set to `true` to allow `safe_heal` auto-remediation on drift (defaults to detect-only)                      |

## papita-ssm-sync

`papita-ssm-sync.service` runs before Docker and renders each SSM parameter under the
guest's prefix to `/run/papita-secrets/<name>.env` (`0400`). A JSON object value
becomes one `KEY=value` line per key. The unit is skipped until the path-scoped
credentials are seeded out of band (never by Ansible, never in Git or state):

```text
/etc/papita/ssm-sync.env   (root, 0400)
PAPITA_SSM_PREFIX=/papita/lab/<app>/<env>
AWS_REGION=<region>
AWS_ACCESS_KEY_ID=...        # aws-bootstrap ssm-sync user for this app/env
AWS_SECRET_ACCESS_KEY=...
```

Then `systemctl start papita-ssm-sync` and check `ls -l /run/papita-secrets`.

### IAM Roles Anywhere (preferred — no static AWS keys)

To replace static `AWS_ACCESS_KEY_ID` / `AWS_SECRET_ACCESS_KEY` with short-lived STS
credentials, enable `rolesanywhere_ca_cert_pem` in `stacks/aws-bootstrap/infra`
(external CA `CERTIFICATE_BUNDLE`, \$0/mo), install `aws_signing_helper` at
`/usr/local/bin/aws_signing_helper`, and seed the guest certificate (`CN` matching
`rolesanywhere_profiles.<key>.cert_cn`) plus:

```ini
# /etc/papita/aws-config (root, 0400)
[default]
region = us-east-2
credential_process = /usr/local/bin/aws_signing_helper credential-process --certificate /etc/papita/certs/client.pem --private-key /etc/papita/certs/client.key --trust-anchor-arn <trust-anchor-arn> --profile-arn <profile-arn> --role-arn <role-arn>
```

```text
# /etc/papita/ssm-sync.env (root, 0400)
PAPITA_SSM_PREFIX=/papita/lab/<app>/<env>
AWS_REGION=us-east-2
AWS_CONFIG_FILE=/etc/papita/aws-config
```

`boto3.client("ssm", region_name=region)` reads `AWS_CONFIG_FILE` and invokes
`credential_process` automatically — no code change needed in `papita-ssm-sync`.

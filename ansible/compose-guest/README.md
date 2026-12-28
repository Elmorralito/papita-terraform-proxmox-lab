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
```

It does not set PVE `keyctl`; that stays a root action on the node after Terraform
create.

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

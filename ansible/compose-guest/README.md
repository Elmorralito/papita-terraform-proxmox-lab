# Compose guest OS baseline

Ansible owns the guest OS baseline. Detect with `--check --diff`; apply only in an
approved window.

T16: `--check` on a clean guest must report `changed=0`. The golden template
must write the same pretty-printed `/etc/docker/daemon.json` as this playbook.
T17: after a hand edit, `--check --diff` must report the drift.

```bash
ansible-playbook -i inventory.ini ansible/compose-guest/baseline.yml --check --diff
```

The playbook talks to guests over SSH. It does not set PVE `keyctl`; that stays a
root action on the node after Terraform create.

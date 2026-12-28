# Papita lab runner (`CT 232`) baseline

Reproducible Ansible baseline for `papita-lab-runner` (`CT 232`). Keeps OS
packages and tooling out of Terraform state (Terraform owns the container;
Ansible owns what runs inside it).

## What it manages

- Debian 13 assertion and `en_US.UTF-8` locale
- `locales`, `python3-venv`, `python3-paramiko`, `gh`
- `/opt/ansible` virtualenv with pinned `ansible-core`
- `community.proxmox` installed system-wide in `/usr/share/ansible/collections`
- `/usr/local/bin/{ansible-playbook,ansible-inventory,ansible-galaxy}` symlinks

## Usage

```bash
cp ansible/runner/inventory.ini.example ansible/runner/inventory.ini
# Edit ansible_host to the PVE node hosting CT 232
ansible-playbook -i ansible/runner/inventory.ini ansible/runner/baseline.yml --check --diff
ansible-playbook -i ansible/runner/inventory.ini ansible/runner/baseline.yml
```

> **Note:** If `galaxy.ansible.com` returns HTTP `503`, install from GitHub:
> `ansible-galaxy collection install --force -p /usr/share/ansible/collections git+https://github.com/ansible-collections/community.proxmox.git`

## Out of scope

- GitHub Actions runner registration token and `/opt/actions-runner` service
  enrollment (seeded out of band, never in Git).

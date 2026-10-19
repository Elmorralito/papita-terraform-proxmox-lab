# Self-hosted GitHub Actions runner for Papita lab IaC

#

# GitHub-hosted ubuntu-latest cannot reach MinIO (QDevice) or Proxmox APIs.

# Use a runner on a lab-reachable host with label `papita-lab`.

#

# Do NOT install on the QDevice Pi (172.16.0.99) — keep corosync-qnetd lean.

# Prefer: workstation with Tailscale, or a small LXC/VM on the cluster.

## Prerequisites

- Repo (or org) admin to add runners
- Host can curl MinIO `:9000` and Proxmox `:8006` (Tailscale OK)
- `unzip` on PATH (CI installs it if missing; `hashicorp/setup-terraform` needs it)
- MagicDNS or a LAN/Tailscale IP for `PROXMOX_VE_ENDPOINT` (CI resolves `*.ts.net` via `100.100.100.100` or pve-001 `172.16.0.101`; no passwordless sudo required)
- `gh` authenticated: `gh auth login`

## Install (Linux x86_64 example)

```bash
# From https://github.com/Elmorralito/papita-terraform-proxmox-lab/settings/actions/runners/new
mkdir -p ~/actions-runner && cd ~/actions-runner
curl -o actions-runner-linux-x64.tar.gz -L \
  https://github.com/actions/runner/releases/download/v2.321.0/actions-runner-linux-x64-2.321.0.tar.gz
tar xzf ./actions-runner-linux-x64.tar.gz

# Replace TOKEN from the GitHub "New self-hosted runner" page
./config.sh --url https://github.com/Elmorralito/papita-terraform-proxmox-lab \
  --token REPLACE_ME \
  --labels papita-lab \
  --name papita-lab-$(hostname -s)

sudo ./svc.sh install
sudo ./svc.sh start
```

Or with GitHub CLI (repo admin):

```bash
cd ~/actions-runner
# After unpacking runner binaries:
gh api -X POST repos/Elmorralito/papita-terraform-proxmox-lab/actions/runners/registration-token \
  --jq .token
# paste into ./config.sh --token …
```

## Labels

| Label         | Purpose                           |
| ------------- | --------------------------------- |
| `self-hosted` | Default                           |
| `papita-lab`  | Workflows that need MinIO/Proxmox |

Phase 2+ reusable apply jobs should use:

```yaml
runs-on: [self-hosted, papita-lab]
```

## Secrets on the runner host / GitHub env

Configure repository or environment secrets (not in git):

| Secret                                  | Use                                                                                                                                               |
| --------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------- |
| `MINIO_ACCESS_KEY` / `MINIO_SECRET_KEY` | Terraform S3 backend                                                                                                                              |
| `PROXMOX_VE_ENDPOINT`                   | Prefer a reachable IP, e.g. `https://172.16.0.101:8006/` or `https://100.64.0.101:8006/` (MagicDNS `*.ts.net` often fails on systemd-resolved) |
| `PROXMOX_VE_API_TOKEN`                  | `user@realm!token=secret`                                                                                                                         |
| `PROXMOX_VE_INSECURE`                   | `true` until cert matches Tailscale IP                                                                                                            |
| `PROXMOX_SSH_PRIVATE_KEY`               | PEM for snippet SSH (optional if runner-owned `~/.ssh/id_ed25519` is readable)                                                                    |
| `PROXMOX_SSH_PUBLIC_KEY`                | Matching public key for guest cloud-init                                                                                                          |
| `PAPITA_CLIENT_READ_TOKEN`              | Hub `dispatch-apply`: read private client repos                                                                                                   |

**SSH gotcha:** user-systemd runners run as the workstation user (e.g. `nkwn`). If
`~/.ssh/id_ed25519` is `root:root` mode `600`, apply cannot read it and snippet
upload fails. Either `chown` the key to the runner user or set the
`PROXMOX_SSH_*` repo secrets.

## Lab status (2026-09-21)

| Item                        | Status                                                                                       |
| --------------------------- | -------------------------------------------------------------------------------------------- |
| Runner `papita-lab-Nkwn-PC` | Registered with labels `self-hosted`, `papita-lab`; user systemd `papita-lab-runner.service` |
| Install dir                 | `~/actions-runner-papita-lab`                                                                |
| MinIO                       | Reachable via Tailscale; user `papita-tf`                                                    |
| Proxmox MCP token           | **HTTP 401** — recreate token for `mcp-agent@pam` / `mcp-cursor` (see below)                 |

### Recreate Proxmox API token (required for reconcile + live guests)

On any PVE node (UI or SSH), create a fresh token for the MCP/Terraform identity, then update `~/.cursor/mcp.json` `mcpServers.proxmox-ve.env`:

- `PVE_HOST` = `pve-endpoint-node-oldtimers.tailnet.example.ts.net` (or any online member)
- `PVE_VERIFY_SSL` = `false` until cert matches Tailscale name
- `PVE_USER` = `user@realm`
- `PVE_TOKEN_ID` = **id only** (not `user!id`)
- `PVE_TOKEN_SECRET` = new secret

Privilege: token ACL on `/` sufficient for guest create (Datastore.AllocateSpace, VM.Allocate, etc.). See ops repo `mcp/proxmox-ve-mcp/docs/PVE_TOKEN_SETUP.md`.

Then: reload MCP in Cursor and set `live_reconciled=true` after a successful list-nodes/guests check.

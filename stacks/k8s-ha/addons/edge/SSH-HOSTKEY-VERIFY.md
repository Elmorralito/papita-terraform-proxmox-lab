# k8s-cp-01 SSH host key verification (do before any SSH)

Observed **on the wire** 2026-10-22 (LAN `172.16.30.21`):

| Type    | SHA256 fingerprint                                   |
| ------- | ---------------------------------------------------- |
| ED25519 | `SHA256:iNx009jPcF+lg1it0ayEArxcbdBe/1JC8dDJoHITxaA` |
| RSA     | `SHA256:AVp1BzL/eGXSfunnWFGZh9qOloMyJismhAaJXqzZh3c` |
| ECDSA   | `SHA256:x6n9G7RvKjMRanXtlfXiFU3l5qwpp54lfr+63IOqA40` |

Stale `~/.ssh/known_hosts` entries differ — treat as **key rotation or MITM until proven**.

## Verify via PVE guest agent (authoritative)

**Verified 2026-10-22:** guest-agent `file-read` of `/etc/ssh/ssh_host_ed25519_key.pub` on VMID **242** (`k8s-cp-01` / `pve-002`) matches the wire ED25519 fingerprint above. `~/.ssh/known_hosts` for `172.16.30.21` was rotated (`ssh-keygen -R` + `ssh-keyscan`).

### Privilege required (MCP token)

`GET .../qemu/{vmid}/agent/file-read` needs **`VM.GuestAgent.FileRead`** (narrower than `VM.GuestAgent.Unrestricted`). With privilege separation on `svcpve@pve!cursor`, effective privs are **user ∩ token**.

Live lab ACL (least privilege — terraform k8s QEMU guests only):

| Path                    | Role                                                    | Subject                                             |
| ----------------------- | ------------------------------------------------------- | --------------------------------------------------- |
| `/vms/240` … `/vms/246` | `MCPGuestAgentFileRead` (`VM.GuestAgent.FileRead` only) | user `svcpve@pve` **and** token `svcpve@pve!cursor` |

See [PVE_TOKEN_SETUP.md](../../../../../papita-proxmox-lab/mcp/proxmox-ve-mcp/docs/PVE_TOKEN_SETUP.md) in `papita-proxmox-lab` for setup/CLI.

### Re-verify

```bash
# Via API token (env from ~/.cursor/mcp.json — do not log the secret)
curl -sk -H "Authorization: PVEAPIToken=${PVE_USER}!${PVE_TOKEN_ID}=${PVE_TOKEN_SECRET}" \
  "https://${PVE_HOST}:8006/api2/json/nodes/pve-002/qemu/242/agent/file-read?file=/etc/ssh/ssh_host_ed25519_key.pub" \
  | jq -r '.data.content' | ssh-keygen -lf -

ssh-keyscan -t ed25519 172.16.30.21 2>/dev/null | ssh-keygen -lf -
```

If fingerprints match the ED25519 row above:

```bash
ssh-keygen -R 172.16.30.21
ssh-keyscan -t ed25519,rsa,ecdsa 172.16.30.21 >> ~/.ssh/known_hosts
```

## Fallback: PVE console

If the token lacks `VM.GuestAgent.FileRead`:

1. PVE UI → `k8s-cp-01` (VMID 242 on `pve-002`) → Console
2. As root/ubuntu: `ssh-keygen -lf /etc/ssh/ssh_host_ed25519_key.pub`
3. Match the ED25519 row, then run the `ssh-keygen -R` / `ssh-keyscan` commands above.

Only then: copy admin kubeconfig and apply `addons/edge/`.

# Apply Tailscale service-channel ACL (T1)

**Cost:** $0 (Personal plan). **Do this before tagging the relay.**

1. Open [Tailscale Access controls](https://login.tailscale.com/admin/acls).
2. Merge `tagOwners` + the single `grants` entry + `tests` / `sshTests` from
   [`tailscale-service-channel.hujson`](tailscale-service-channel.hujson) into the live policy.
   Keep existing maintenance grants; **do not** add `tag:aws-edge → 172.16.0.0/16`.
3. Save — ACL tests must pass in the UI.
4. Mint a **one-off** auth key with tag `tag:aws-edge`, put in gitignored tfvars as `ts_auth_key`,
   set `ts_advertise_tags = "tag:aws-edge"`, then:
   `terraform apply -replace='aws_instance.relay[0]'`.
5. Confirm the device shows `tag:aws-edge` and policy tests still pass.

### Automated merge (preferred)

1. Create an API key at https://login.tailscale.com/admin/settings/keys
   (scopes that can read/write ACL; short expiry).
2. Put it in `papita-proxmox-lab/.env` as `TAILSCALE_API_KEY=tskey-api-…`
   (replace the `REPLACE_ME` placeholder).
3. Run:

```bash
set -a && source /path/to/papita-proxmox-lab/.env && set +a
./stacks/aws-edge/policy/merge-service-channel-acl.sh
```

The script **merges** (does not replace) the live ACL: adds missing `tagOwners`, the
`tag:aws-edge → tag:k8s-public-gw:tcp/443` grant, hosts, `tests`, and `sshTests`.

# aws-edge

Public HTTPS edge for option H on the Free plan ([PUBLIC-EXPOSURE.md](../../docs/PUBLIC-EXPOSURE.md)
Amendment A + §19.3).

## Owns

| Layer | Resources |
| --- | --- |
| DNS | Route 53 public hosted zone, CAA, `origin.` AAAA, aliases to CloudFront |
| TLS | ACM wildcard + apex in **us-east-1** (CloudFront requirement) |
| CDN | CloudFront pay-as-you-go (no WAF, no flat-rate plan): geo restriction, `X-Origin-Verify`, managed cache/origin/response policies |
| Identity | Cognito user pool (admin-create-only, TOTP MFA), prefix domain, confidential app client. Google / GitHub (OIDC shim) + PreSignUp opt-in: [FEDERATION.md](./FEDERATION.md) |
| Relay | IPv6-only VPC + Free-plan–eligible instance (default `t3.micro`), SG limited to CloudFront origin-facing IPv6 prefix list, `papita-relay` instance role |
| IAM | `papita-certmanager` user (Route 53 record-scoped; **no** access key in Terraform); `papita-caddy-dns01` for Compose edge-gw (same TXT scope, separate key); `papita-caddy-dns01-hatchet` for CT-HATCHET (TXT on the two hatchet challenge names only) |

## Out of scope (Amendment A)

- WAF / Shield / flat-rate plan / Route 53 Domains / DNSSEC
- OIDC CI roles (use `papita-tf-plan` / `papita-tf-apply-aws` keys in GitHub Environments)
- Cluster add-ons (Envoy Gateway, cert-manager, Tailscale operator) — `stacks/k8s-ha/addons/`
- Domain purchase — buy at an external registrar, then set `domain_name` and point NS at the zone outputs

## Multi-app edge

One CloudFront distribution + one wildcard cert + one relay serve **all** apps under
`*.<domain>`. Hostname selects the app at **Envoy** (`HTTPRoute`), not at CloudFront/HAProxy.

| Host | App |
| --- | --- |
| `piggies.agroinversionesrbsas.com` | Piggies-VetPharma-Track (first) |
| `<next>.agroinversionesrbsas.com` | future apps (same edge) |

## Security checklist (service channel)

1. Merge [`policy/tailscale-service-channel.hujson`](policy/tailscale-service-channel.hujson) — grant is **only** `tag:aws-edge → tag:k8s-public-gw:tcp/443`.
2. Cluster manifests: [`../k8s-ha/addons/edge/`](../k8s-ha/addons/edge/) (origin-verify header + Cognito OIDC + rate limit).
3. Rotate `origin_verify_secret` whenever it may have leaked; keep CloudFront and k8s Secret in lockstep.
4. Relay uses `tag:aws-edge` only after ACL `tagOwners` includes it (pilot: applied).
5. Do **not** enable Google/GitHub on the pool without PreSignUp — [FEDERATION.md](./FEDERATION.md).

## Prerequisites

1. `stacks/aws-bootstrap` applied (done).
2. Domain bought externally (lock, privacy, auto-renew on).
3. Sensitive values ready (password manager, not git):
   - `origin_verify_secret` (same value later copied into the cluster `origin-verify` Secret)
4. Owner profile: `AWS_PROFILE=Proxmox-AWS-Agent` +
   `eval "$(aws configure export-credentials --profile Proxmox-AWS-Agent --format env)"`
5. For the relay join: a **one-off** Tailscale auth key that can assign `tag:aws-edge`
   (see below). Do not commit the key. Free-plan SCP blocks SSM — key goes in gitignored tfvars.

## Apply (owner, until CI keys exist)

```bash
cd stacks/aws-edge/infra
export AWS_PROFILE=Proxmox-AWS-Agent AWS_REGION=us-east-2
eval "$(aws configure export-credentials --profile Proxmox-AWS-Agent --format env)"
cp backend.hcl.example backend.hcl
terraform init -reconfigure -backend-config=backend.hcl

# Validate / empty plan (no domain yet):
terraform plan

# After the domain is bought:
terraform plan \
  -var='domain_name=YOUR.COM' \
  -var='origin_verify_secret=…' \
  -var='geo_restriction_locations=["CO","US"]'
# review, then terraform apply with the same vars (use a tfvars file that is gitignored)
```

### Tailscale auth key (relay)

Free-plan org SCP denies SSM Session Manager and Parameter Store for the relay role, so the
auth key is passed through Terraform user-data (not SSM).

In the Tailscale **Access controls** ACL, ensure a tag owner exists first:

```json
"tagOwners": {
  "tag:aws-edge": ["autogroup:admin"]
}
```

Then → Keys → Generate auth key:

- Reusable: **no** (one-off)
- Expiration: short (e.g. 1 hour)
- Tags: `tag:aws-edge` (or leave untagged and set `ts_advertise_tags = ""`)

Then put it in gitignored `terraform.tfvars` and replace the instance once:

```hcl
ts_auth_key = "tskey-auth-…"
# optional override; first host stays primary until a later flip window:
# relay_backend_hosts = ["k8s-public-gw", "edge-a", "edge-b"]
# relay_backend_host = "k8s-public-gw"
```

```bash
terraform apply -replace='aws_instance.relay[0]'
# after console shows "tailscale joined", remove ts_auth_key from tfvars (user_data is ignored)
```

`relay_backend_hosts` is the ordered MagicDNS list. Default keeps `k8s-public-gw`
primary and adds Compose `edge-a` / `edge-b` as health-checked backups. Empty list
falls back to `relay_backend_host`. A custom `relay_backend_host` still wins while
the list remains the default, so older single-host overrides keep working. After
Tailscale join, HAProxy backends are pinned to each host's Tailscale IPv4. If a
name has no address yet, the hostname stays with `init-addr none`. A normal apply
does not change the live relay because
`user_data` is ignored; replace the instance in its own window. Do not flip the
primary until CloudFront smoke, latency, and login pass. Host/SNI still selects
`piggies` vs others.

After the first apply with a domain:

1. Copy nameservers from `terraform output name_servers` into the registrar.
2. Wait for ACM validation (`terraform output acm_certificate_arn`).
3. Copy Cognito client secret once: `terraform output -raw cognito_client_secret` → k8s Secret (never commit).
4. Create the `papita-certmanager` access key out of band → k8s Secret `route53-certmanager`.

## State

`s3://…/aws-edge/lab/terraform.tfstate` (`use_lockfile = true`). Readable/writable by
`papita-tf-plan` / `papita-tf-apply-aws` (keys out of band).

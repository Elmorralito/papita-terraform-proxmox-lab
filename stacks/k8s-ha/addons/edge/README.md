# Cluster public edge (Option H) — security-first

Shared HTTPS plane for **all** apps under `*.agroinversionesrbsas.com`.
First app hostname: `piggies` → Piggies-VetPharma-Track only.

Path: CloudFront → IPv6 relay (`tag:aws-edge`) → Tailscale → Envoy Gateway
(`tag:k8s-public-gw`) → app `HTTPRoute`.

## Threat model (must hold)

| Control | Enforcement |
| --- | --- |
| No home WAN forward | Option H — no OpenWrt DNAT |
| Relay → lab | Tailscale grant **only** `tag:aws-edge → tag:k8s-public-gw:tcp/443` |
| Bypass of CloudFront | `X-Origin-Verify` header match on every public `HTTPRoute` |
| Identity | Cognito OIDC + **software MFA** on the user pool (already ON in Terraform) |
| Rate limit | Envoy `BackendTrafficPolicy` local limit (WAF out of Free-plan budget) |
| LAN VIP `.51` | Optional MetalLB for **LAN admin tests only** — never WAN-forward |
| CNI NetworkPolicy | **Not enforced** until Canal (Flannel today) — gate before 2nd public app |
| CAA | Route 53 allows `amazon.com` + `letsencrypt.org` only |
| SSH to CP | Verify host key via PVE console before updating `known_hosts` (key rotated) |

## In-budget risk status (Option H / Free plan)

| ID | Risk | Status |
| --- | --- | --- |
| T1 | Relay broad LAN access | **ACL fragment ready** — apply in admin UI |
| R15 | CF↔origin MITM | https-only + TLS1.2 + LE wildcard + origin-verify |
| R16 | DoS | Geo allowlist CO/US + Envoy local RL (no WAF) |
| R18 | Origin header leak | Rotated 2026-10-21; rotate with CF + k8s Secret |
| R13 | Lateral movement | Deferred: Canal before 2nd app ($0, ops cost) |
| DNSSEC | Zone signing | Out of budget (KMS denied) — registrar lock + CAA |
| WAF | Edge WAF | Out of Free-plan SCP |
| SSM | Relay shell | SCP-denied — rebuild/replace only |
| SSH host key | CP `172.16.30.21` | Verified via PVE guest agent; known_hosts updated 2026-10-22 |

## Apply order (cluster-admin kubeconfig)

Admin kubeconfig (workstation): `~/.kube/k8s-ha-admin.conf` (pulled via PVE guest-agent
FileRead; API VIP `172.16.30.10` + `tls-server-name`).

### Live status (2026-10-22)

| Piece | State |
| --- | --- |
| Gateway API CRDs | installed (v1.3.0) |
| Envoy Gateway | `eg` helm v1.9.2, Envoy `distroless-v1.39.3` |
| cert-manager | v1.17.2 + LE wildcard Ready |
| Gateway `public` | Programmed; MetalLB `172.16.30.51` |
| LAN smoke | no header → **404**; with `X-Origin-Verify` → **302 Cognito** |
| Tailscale `tag:k8s-public-gw` + relay `tag:aws-edge` | **live** (service-channel ACL applied) |
| Public E2E | no header → **403**; with `X-Origin-Verify` → **302 Cognito Hosted UI** |
| Cognito Google/GitHub federation | **not enabled** — see [`FEDERATION.md`](../../../aws-edge/FEDERATION.md) |
| Canal / NetworkPolicy | **deferred** until before a second public app |

Ops reminders (already done for the pilot; re-run after rebuilds):

1. Tailscale ACL:
   [`policy/tailscale-service-channel.hujson`](../../../aws-edge/policy/tailscale-service-channel.hujson)
2. Gateway Service expose (`tag:k8s-public-gw`, hostname `k8s-public-gw`).
   Apply `tailscale-public-gw.yaml` (includes PVC `k8s-public-gw-state` — **never**
   `emptyDir` for Tailscale state or MagicDNS collides as `k8s-public-gw-N`).
3. Relay join with `ts_advertise_tags = "tag:aws-edge"` (one-off key + `-replace`).
4. Piggies route: `scripts/apply-piggies-route.sh` (substitutes origin-verify from `.secrets`).

### SSH host-key note

`172.16.30.21` host keys were verified via PVE guest agent (ED25519 match) and
`known_hosts` refreshed 2026-10-22 — see [SSH-HOSTKEY-VERIFY.md](./SSH-HOSTKEY-VERIFY.md).
**Do not** use `StrictHostKeyChecking=no` if fingerprints diverge again.

## Validation

```bash
# Without origin header → not the app (404/403)
curl -skI https://piggies.agroinversionesrbsas.com/

# With header (from password manager / .secrets) → Cognito redirect
curl -skI -H "X-Origin-Verify: $(cat ../../../.secrets/origin_verify_agroinversionesrbsas.txt)" \
  https://piggies.agroinversionesrbsas.com/
```

LAN-only (optional MetalLB `.51`):

```bash
curl --resolve piggies.agroinversionesrbsas.com:443:172.16.30.51 \
  -skI https://piggies.agroinversionesrbsas.com/
```

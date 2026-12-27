# edge-gw service configs (P1b)

Hub templates for Caddy, Keepalived, and Tailscale on CT-EDGE-A/B.

P1b backends stay on the existing K8s ingress VIP from cluster-facts.
The Compose edge VIP is LAN-only until a later relay window.

Live install, key copy, tun/capability exceptions, and SG attach each need a
separate approval. These files do not SSH to the guests.

## Runtime files that stay off Git

- `/etc/caddy/origin-verify` — same value the K8s ingress already checks
- Caddy DNS-01 key for `papita-caddy-dns01`
- Tailscale auth key tagged `tag:k8s-public-gw`
- `/etc/keepalived/vrrp.pass`

## Tailscale

Join with `--advertise-tags=tag:k8s-public-gw`. Keep that tag until P5 (C6).
Do not change the AWS relay or the ACL in this step.

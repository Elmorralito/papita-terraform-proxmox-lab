# CT-HATCHET service configs (P1c window 2)

Hub templates for the CT-HATCHET rehearsal: Hatchet Lite v0.114.2 and a throwaway
Postgres in Compose, with Caddy on the guest terminating TLS on 443.

The rehearsal proves Docker-in-LXC, Caddy DNS-01 TLS and the `hatchet` group path
(443 from K8s nodes, the Compose band, the tailnet and the LAN gateway).
It never touches the live `hatchet` database, its keysets or the K8s engine.
`terraform output -raw planned_compose` and `planned_caddyfile` render the files.

- `dashboard_host` and `grpc_host` are `hatchet.<apex>` and `hatchet-grpc.<apex>`.
  The apex comes from `stacks/edge-gw/config/routes.yaml`.
- Hatchet ports 8888 and 7070 bind to loopback. Postgres has no published port.
- Metrics (9090) stay inside the container until CT-MON.

Guest install, key copy and teardown each need a separate approval.
These files do not SSH to the guest.

## Runtime files that stay off Git

- `/etc/caddy/aws-credentials` — access key for `papita-caddy-dns01-hatchet` (0400 caddy)
- `/etc/caddy/caddy.env` — `CADDY_ACME_EMAIL`, `AWS_REGION`, `AWS_SHARED_CREDENTIALS_FILE`
- `/etc/papita-hatchet/postgres.env` — throwaway `POSTGRES_PASSWORD`, generated on the guest
- `/etc/papita-hatchet/hatchet.env` — `DATABASE_URL` for the throwaway DB, `ADMIN_EMAIL`, `ADMIN_PASSWORD`

## Teardown

`docker compose down -v` removes the rehearsal DB and keysets. Caddy and its certificates
stay for the engine move, which uses exported keysets and the live database.

## Window 3: engine move (`compose.prod.yaml.tftpl`)

The prod compose runs only Hatchet Lite, on the same pinned image as K8s. It points at the
live `hatchet` DB on CT-PG and mounts `/srv/papita-hatchet/config` (0700 root), seeded with
the K8s config PVC's `server.yaml` and `database.yaml`. Those files hold the JWT and master
keysets inline, so a fresh config would break existing data and tokens. Each step is gated:

1. Before the window: K8s config PV reclaim `Retain`, a root-only keyset backup, and a
   `pg_dump -Fc` of `hatchet` on CT-PG.
2. Write `/etc/papita-hatchet/hatchet.env` (0400 root) from the hatchet prod SSM entries
   (owner-run; agents do not read secrets).
3. Scale K8s `hatchet-lite` to 0 and Piggies preprod to 0. Never run two engines on the DB.
4. Copy the config files into `/srv/papita-hatchet/config`, `docker compose up -d`, then
   enable Caddy. Check health, dashboard login and registered workflows.
5. LAN DNS for `hatchet.<apex>` and `hatchet-grpc.<apex>` on the OpenWrt routers.
6. Issue a Piggies API token from the moved engine (`SERVER_URL` changes), store it in SSM,
   and point Piggies at `hatchet-grpc.<apex>:443` with TLS.

Rollback: `docker compose down` (no `-v`; the config is a host path), scale K8s
`hatchet-lite` back to 1, and revert the Piggies settings and token.

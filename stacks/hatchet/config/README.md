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

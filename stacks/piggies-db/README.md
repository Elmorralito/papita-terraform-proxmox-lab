# `stacks/piggies-db` — Dedicated Piggies Production PostgreSQL VM (`vm:265`)

Dedicated QEMU VM (`piggies-db`, `172.16.20.65/16`) isolating `Piggies-VetPharma-Track`
production data (VFD compliance records and append-only `input_transaction` ledger) from
shared `ct:230` (`misc-core-postgres`).

## Spec

| Field | Value |
| :--- | :--- |
| VMID / Name | `265` / `piggies-db` (cloned from template `9000` `debian-13-genericcloud`) |
| Compute | `4 vCPU` / `8 GiB RAM` / `64 GiB` disk on `truenas-nfs-pve` |
| Placement & HA | Primary `pve-002` (co-located with `ct:264` `piggies-prod`), HA failover `pve-002 → pve-003 → pve-001 → pve-004 → pve-005` |
| Delete Protection | `protection = true` |
| Firewall | `piggies-db` SG (`input_policy = DROP`): TCP `5432` **only** from `172.16.20.64` (`ct:264`), SSH `22` only from `CT-RUNNER` + tailnet subnet routers, `9100` from `CT-MON` |

## Rollout & Cutover Order

1. **Apply `stacks/pve-firewall` first** (creates the `piggies-db` security group and tightens `stateful` on `ct:230`).
2. **Apply `stacks/piggies-db`** via `terraformer apply` (creates `vm:265` and attaches the `piggies-db` firewall group).
3. **Install & tune PostgreSQL 18 on `vm:265`** (`172.16.20.65`):
   - Set `listen_addresses = '172.16.20.65,localhost'`, `ssl = on`, `password_encryption = scram-sha-256`, `shared_buffers = 2GB`, `effective_cache_size = 6GB`, `work_mem = 16MB`, `maintenance_work_mem = 512MB`, `max_connections = 200`.
   - Restrict `/etc/postgresql/18/main/pg_hba.conf` to `hostssl piggies_prod piggies_app 172.16.20.64/32 scram-sha-256`.
   - Configure daily `pg_dump` / WAL archiving to S3 or `truenas-nfs-logs`.
4. **Cutover from `ct:230` (`172.16.20.10`) to `vm:265` (`172.16.20.65`):**
   - Put `piggies-prod` (`ct:264`) into maintenance / stop API & worker containers briefly.
   - Run `pg_dump -Fc` from `ct:230` and `pg_restore` into `vm:265`, verify row counts (`input_transaction`, `vfd`, `inventory_lot`).
   - Update `DATABASE_URL` in AWS SSM Parameter Store under `/papita/lab/piggies/prod` to point to `172.16.20.65:5432` with `sslmode=require`, run `papita-ssm-sync` on `ct:264`, and restart the Compose stack.
   - Keep `ct:230`'s old `piggies` database read-only as a rollback snapshot for 7 days before dropping it.

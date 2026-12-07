# misc-core Postgres (CT 230) rebuild and recovery

Runbook after the 2026-12-04 incident: an `atlantis apply` destroyed CT 230 and the recreate failed
(see [PR #122](https://github.com/Elmorralito/papita-terraform-proxmox-lab/pull/122)). Steps marked
**LIVE** change real infrastructure; run them only with the owner's go-ahead. Never print or commit
`DATABASE_URL`, passwords, or dump files.

## 0. Blast radius

| Consumer                                          | Uses CT 230?                                | Effect now                                                                       |
| ------------------------------------------------- | ------------------------------------------- | -------------------------------------------------------------------------------- |
| Piggies **prod** (`piggies-vetpharma`)            | Yes, DB `piggies`                           | API and workers cannot reach the DB                                              |
| Hatchet Lite (`orchestrator`)                     | Yes, DB `hatchet`                           | Down; all tenants (`piggies-preprod`, `piggies-prod`, `papita-prod`) cannot work |
| Piggies **preprod** (`piggies-vetpharma-preprod`) | No, own in-cluster Postgres                 | DB fine, but its Hatchet tenant is down                                          |
| `save-ma-money`                                   | Hatchet tenant `papita-prod`; DB unverified | Check where its own DB lives                                                     |

## 0a. What was actually done on 2026-12-04 (fast path, preferred)

The weekly `papita-vzdump-all.sh` cron (Sundays 02:00, installed by setup step 16) had been writing
`vzdump-lxc-230-*.tar.zst` to **`local` storage on pve-001** (`/var/lib/vz/dump`). Those archives
include both volumes (`rootfs` and `mp0` = PGDATA) and the full CT config (OCI entrypoint, env,
host-managed network), so no image pull or manual role/DB bootstrap was needed.

1. **DNS on pve-001** (blocked OCI pulls): Tailscale had rewritten `/etc/resolv.conf` and its fallback
   `/etc/resolv.pre-tailscale-backup.conf` was empty. Fix: write
   `search oldtimers.izkolabs.com` + `nameserver 172.16.0.1` into the backup file, then
   `tailscale set --accept-dns=false && tailscale set --accept-dns=true`.
2. **Restore (LIVE)**: `pct restore 230 /var/lib/vz/dump/vzdump-lxc-230-<newest>.tar.zst --storage truenas-nfs-main --unprivileged 1`
   (about 3 minutes), then `pct start 230`.
3. **Verify**: `pct exec 230 -- psql -U postgres -l`; check `alembic_version` and row counts. Postgres
   stats reset after crash recovery, so use real `count(*)`, not `n_live_tup`.
4. **Fresh backup**: `vzdump 230 --storage truenas-nfs-logs --mode suspend --compress zstd`.
5. **Schema catch-up**: the restored DB is at the Alembic revision of the backup date; run the
   migrate Job (section 6) before relying on the app.
6. **Terraform**: re-adopt the restored CT with a temporary root-module `import` block
   (`to = module.postgres.proxmox_virtual_environment_container.postgres[0]`, `id = "pve-001/230"`),
   apply, then remove the block in a follow-up PR. Requires `ignore_changes` on the whole
   `operating_system` block (import does not populate it; see the module README). Done on 2026-12-04
   in #122, #123 and the block removal that follows: 1 imported, 4 added, 0 destroyed.

Result: data as of 2026-11-22 05:08 UTC (12 days stale), Hatchet tenants intact, so sections 5 and 7
below are only needed if no archive is available. The rest of this document is the from-scratch path.

## 1. Pick a restore source (best first)

1. **TrueNAS snapshot of `main_data_storage`** or a `vzdump` archive on any node's `local` storage
   (`/var/lib/vz/dump`). `truenas-nfs-logs` was empty (180 KB) on 2026-12-04.
2. **Preprod mirror**: preprod is periodically refreshed from a prod `pg_dump`
   ([preprod-environment.md](https://github.com/Elmorralito/Piggies-VetPharma-Track/blob/main/docs/preprod-environment.md)).
   Dump it with `pg_dump --format=custom --no-owner --no-acl`. It can be newer than the files below,
   but contains preprod-only changes.
3. **Local dumps** on the maintainer Mac, `Piggies-VetPharma-Track/.tmp/` (gitignored, never commit):
   - `piggies-20261108-2212.dump` (3.5 MB, custom format, PG16)
   - `db-snapshot-20261109-195138.sql.gz` (0.98 MB, PG16.15, 63 tables, Alembic `0089_dashboard_tab_flags`)

   About 25 days stale. Copy both somewhere safe before doing anything else.

Everything written after the source's timestamp is lost.

## 2. Freeze writers (LIVE)

```bash
export KUBECONFIG=~/.kube/k8s-ha-admin.conf
kubectl -n piggies-vetpharma scale deploy --all --replicas=0
kubectl -n orchestrator scale deploy/hatchet-lite --replicas=0
```

Do not run `helm upgrade` or `dispatch-helm-deploy` until section 8.

## 3. Fix DNS on `pve-001` (LIVE)

The OCI pull failed with `lookup registry-1.docker.io on [fd7a:115c:a1e0::53]:53: server misbehaving`.
That is Tailscale MagicDNS; nodes are set up with `tailscale up --accept-dns` (setup step 9).

```bash
getent hosts registry-1.docker.io           # must resolve
skopeo inspect docker://docker.io/library/postgres:18 >/dev/null && echo pull-ok
```

Fix one of: add global nameservers (with "Override local DNS") in the Tailscale admin DNS settings,
or `tailscale set --accept-dns=false` on the node with a working `/etc/resolv.conf`. The first fixes
every node; the second is per node. Do not continue until both commands succeed.

## 4. Recreate the CT (LIVE, via Atlantis)

Prerequisites: DNS fixed, the Terraform token has `VM.Backup` and `Datastore.AllocateSpace` on
`truenas-nfs-logs`, and PR #122 CI is green.

1. Comment `atlantis apply` on PR #122 (never the Merge button). CT 230 does not exist, so the
   apply creates the OCI image, CT, HA resource and rule, and the backup job with 0 destroys.
2. If it fails midway, fix the cause and re-apply. Do **not** run `terraform destroy`.
3. Verify: CT 230 `running` on a `pve-00N` node, `pg_isready -h 172.16.20.10` succeeds.

## 5. Server settings and roles (LIVE)

Connect as superuser with `terraform output -json postgres_credentials` (sensitive, from CI state).

1. `ALTER SYSTEM SET max_connections = 200;` then reboot the CT from the PVE UI (HA restarts it).
   The previous CT had this; a fresh one does not.
2. **Hatchet**: run `stacks/k8s-ha/addons/orchestrator/sql/01-create-hatchet-db.sql` but use the
   password already in Secret `orchestrator/hatchet-lite` (`DATABASE_URL`), so nothing else changes.
   If it is not recoverable, set a new one and patch the Secret.
3. **Piggies**: create the role and DB named in Secret `piggies-vetpharma-app` (`DATABASE_URL`),
   then set `ALTER DATABASE ... SET timezone TO 'UTC'` for both DBs.
4. Piggies uses RLS and `SET LOCAL ROLE piggies_app`. Apply the `piggies_app` grants from step 4 of
   the mirror procedure in `preprod-environment.md` (role, `GRANT ... ON ALL TABLES/SEQUENCES`,
   default privileges, `GRANT piggies_app TO CURRENT_USER`).

## 6. Restore Piggies data (LIVE)

```bash
# custom dump
pg_restore --no-owner --no-acl -d <piggies-db> piggies-20261108-2212.dump
# or the SQL snapshot
gunzip -c db-snapshot-20261109-195138.sql.gz | psql -v ON_ERROR_STOP=1 -d <piggies-db>
```

Dumps from PG16 restore into PG18. Then scale **one** backend replica up and run
`kubectl -n piggies-vetpharma exec deploy/<backend> -- sh -c 'cd /app && alembic upgrade head'`
(the dumps are behind HEAD), and **re-apply the `piggies_app` grants** so new tables get them.
Smoke test: sign in, pick a tenant, load the workbench.

## 7. Rebuild Hatchet metadata (LIVE)

The `hatchet` DB is empty, so tenants and tokens are gone. From
`stacks/k8s-ha/addons/orchestrator/scripts/`:

```bash
kubectl -n orchestrator scale deploy/hatchet-lite --replicas=1      # migrates the schema on start
./create-tenant.sh piggies-preprod piggies-preprod production
./create-tenant.sh piggies-prod piggies-prod production
./create-tenant.sh papita-prod papita-prod production
./mint-tenant-token.sh piggies-prod piggies-prod-isolated piggies-vetpharma piggies-hatchet
./mint-tenant-token.sh piggies-preprod piggies-preprod-isolated piggies-vetpharma-preprod piggies-hatchet
./mint-tenant-token.sh papita-prod papita-prod save-ma-money papita-hatchet
./disable-default-tenant-crons.sh
./acceptance-check.sh
```

Restart each app's workers afterwards so they pick up the new tokens.

## 8. Prod Helm release (LIVE)

The release was already stuck (`pending-upgrade`, failed revisions 31-32). Run
`helm rollback piggies-vetpharma 30 -n piggies-vetpharma`, scale the apps back up, then upgrade
through the hub `dispatch-helm-deploy` once the API VIP is stable.

## 9. Prove the backups (LIVE)

1. Run the new backup job once (Datacenter, Backup, Run now) or
   `vzdump 230 --storage truenas-nfs-logs --mode snapshot --compress zstd`.
   Confirm a non-empty archive in `truenas-nfs-logs`.
2. Test restore: `pct restore 899 <archive> --storage truenas-nfs-main`. **Do not start it** (same IP
   as CT 230). Then destroy CT 899.
3. These backups share a NAS with the data. Add an off-box logical `pg_dump` on a schedule.

## 10. Done when

- [ ] `pg_isready -h 172.16.20.10` is OK and `SHOW max_connections;` returns 200
- [ ] Piggies prod sign-in works; `alembic current` equals HEAD
- [ ] `acceptance-check.sh` passes and workers assign tasks in all three tenants
- [ ] A backup archive exists and a test restore succeeded
- [ ] PR #122 is merged and `prevent_destroy` is in effect

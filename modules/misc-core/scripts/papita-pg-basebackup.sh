#!/bin/bash
# Nightly physical base backup of the Postgres CT.
# Install on every PVE node. The node that currently runs the CT takes the backup;
# the other nodes exit 0. The archive is written to the logs NFS storage.
#
# vzdump of this unprivileged CT stages a suspend-mode copy. When that staging
# directory is on NFS, lxc-usernsexec tar cannot read 0700 directories owned by
# non-root container users. Keep /etc/vzdump.conf tmpdir on local disk, and keep
# this base backup as the consistent Postgres restore point.
set -euo pipefail

CTID="${PAPITA_PG_CTID:-230}"
STORAGE_SUFFIX="${PAPITA_PG_BACKUP_STORAGE_SUFFIX:-nfs-logs}"
KEEP_DAYS="${PAPITA_PG_BACKUP_KEEP_DAYS:-7}"
LOG_TAG="papita-pg-basebackup"

log() {
  logger -t "$LOG_TAG" -- "$*" 2>/dev/null || true
  printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

ct_status="$(pct status "$CTID" 2>/dev/null || true)"
if [[ "$ct_status" != "status: running" ]]; then
  exit 0
fi

mount_path="$(awk -v suffix="$STORAGE_SUFFIX" '
  /^nfs: / { id = $2 }
  $1 == "path" && id ~ suffix "$" { print $2; exit }
' /etc/pve/storage.cfg)"
if [[ -z "$mount_path" ]] || ! findmnt -n "$mount_path" >/dev/null; then
  log "logs NFS storage ending in ${STORAGE_SUFFIX} is not mounted"
  exit 1
fi

dest_dir="${mount_path}/dump/pg-basebackup"
mkdir -p "$dest_dir"
chmod 0700 "$dest_dir"

stamp="$(date -u +%Y%m%dT%H%M%SZ)"
partial="${dest_dir}/pg-${CTID}-${stamp}.tar.zst.partial"
final="${dest_dir}/pg-${CTID}-${stamp}.tar.zst"

cleanup() {
  rm -f "$partial"
}
trap cleanup EXIT

log "starting base backup of ct ${CTID}"
pct exec "$CTID" -- runuser -u postgres -- \
  pg_basebackup --pgdata=- --format=tar --wal-method=fetch --checkpoint=fast \
  | zstd -T1 -q >"$partial"

if ! zstd -t "$partial"; then
  log "base backup archive failed integrity check"
  exit 1
fi
chmod 0600 "$partial"
mv "$partial" "$final"
trap - EXIT
log "wrote $(basename "$final") ($(du -h "$final" | awk '{print $1}'))"

find "$dest_dir" -maxdepth 1 -type f -name "pg-${CTID}-*.tar.zst" -mtime +"$KEEP_DAYS" -delete

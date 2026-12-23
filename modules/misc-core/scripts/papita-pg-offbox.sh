#!/bin/bash
# Copy the newest CT 230 base backup from the logs NFS storage onto this node's
# local disk. Run on pve-002 so the copy is not on the NAS.
set -euo pipefail

CTID="${PAPITA_PG_CTID:-230}"
STORAGE_SUFFIX="${PAPITA_PG_BACKUP_STORAGE_SUFFIX:-nfs-logs}"
DEST="${PAPITA_PG_OFFBOX_DIR:-/var/lib/vz/pg-offbox}"
KEEP_DAYS="${PAPITA_PG_OFFBOX_KEEP_DAYS:-7}"
LOG_TAG="papita-pg-offbox"

log() {
  logger -t "$LOG_TAG" -- "$*" 2>/dev/null || true
  printf '%s %s\n' "$(date -u +%Y-%m-%dT%H:%M:%SZ)" "$*"
}

mount_path="$(awk -v suffix="$STORAGE_SUFFIX" '
  /^nfs: / { id = $2 }
  $1 == "path" && id ~ suffix "$" { print $2; exit }
' /etc/pve/storage.cfg)"
if [[ -z "$mount_path" ]] || ! findmnt -n "$mount_path" >/dev/null; then
  log "logs NFS storage ending in ${STORAGE_SUFFIX} is not mounted"
  exit 1
fi

src_dir="${mount_path}/dump/pg-basebackup"
latest="$(find "$src_dir" -maxdepth 1 -type f -name "pg-${CTID}-*.tar.zst" -printf '%T@ %p\n' | sort -n | tail -1 | cut -d' ' -f2-)"
if [[ -z "$latest" ]]; then
  log "no base backup found in ${src_dir}"
  exit 1
fi

mkdir -p "$DEST"
chmod 0700 "$DEST"
name="$(basename "$latest")"
partial="${DEST}/${name}.partial"
final="${DEST}/${name}"

if [[ -f "$final" ]]; then
  log "${name} already copied"
else
  cp -- "$latest" "$partial"
  if ! zstd -t "$partial"; then
    rm -f "$partial"
    log "off-box copy failed integrity check"
    exit 1
  fi
  chmod 0600 "$partial"
  mv "$partial" "$final"
  log "copied ${name}"
fi

find "$DEST" -maxdepth 1 -type f -name "pg-${CTID}-*.tar.zst" -mtime +"$KEEP_DAYS" -delete

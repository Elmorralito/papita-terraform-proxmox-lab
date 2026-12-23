#!/bin/bash
# Install the CT 230 base-backup job and local vzdump staging on one PVE node.
# Run as root on each PVE node. Does not start a backup.
set -euo pipefail

if [[ "$(id -u)" -ne 0 ]]; then
  echo "run as root on a PVE node" >&2
  exit 1
fi

here="$(cd "$(dirname "$0")" && pwd)"
install -m 0755 "${here}/papita-pg-basebackup.sh" /usr/local/sbin/papita-pg-basebackup.sh

mkdir -p /var/tmp/vzdump
chmod 0700 /var/tmp/vzdump
conf=/etc/vzdump.conf
touch "$conf"
if grep -qE '^[[:space:]]*tmpdir:' "$conf"; then
  sed -i -E 's#^[[:space:]]*tmpdir:.*#tmpdir: /var/tmp/vzdump#' "$conf"
else
  printf '\n# Stage suspend-mode copies on local disk. NFS staging makes\n# lxc-usernsexec tar fail on 0700 directories owned by non-root CT users.\ntmpdir: /var/tmp/vzdump\n' >>"$conf"
fi

cat >/etc/cron.d/papita-pg-basebackup <<'EOF'
# Papita: Postgres CT base backup. Only the node running CT 230 writes it.
SHELL=/bin/bash
PATH=/usr/local/sbin:/usr/local/bin:/sbin:/bin:/usr/sbin:/usr/bin
15 1 * * * root /usr/local/sbin/papita-pg-basebackup.sh >>/var/log/papita-pg-basebackup.log 2>&1
EOF
chmod 0644 /etc/cron.d/papita-pg-basebackup
echo "installed papita-pg-basebackup and local vzdump tmpdir"

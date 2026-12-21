#!/usr/bin/env bash
# Build / refresh Proxmox QEMU cloud-init template VMID 9000 from Debian 13 genericcloud.
# Run on a PVE node (or: ssh root@<entry> 'bash -s' < this-script).
# Does NOT use Ubuntu. Existing k8s guests are untouched.
set -euo pipefail

VMID="${VMID:-9000}"
NAME="${NAME:-debian-13-genericcloud}"
NODE_STORAGE="${NODE_STORAGE:-truenas-nfs-main}"
MEDIA_STORAGE="${MEDIA_STORAGE:-truenas-nfs-media}"
BRIDGE="${BRIDGE:-vmbr0}"
DISK_GB="${DISK_GB:-20}"
MEMORY_MB="${MEMORY_MB:-2048}"
CORES="${CORES:-2}"
CIUSER="${CIUSER:-debian}"

# Official Debian Cloud Team image (trixie / 13). genericcloud = slim driver set for VMs.
IMAGE_URL="${IMAGE_URL:-https://cloud.debian.org/images/cloud/trixie/latest/debian-13-genericcloud-amd64.qcow2}"
WORKDIR="${WORKDIR:-/var/tmp/papita-cloud-template}"
IMAGE_PATH="${WORKDIR}/debian-13-genericcloud-amd64.qcow2"

log() { printf '%s %s\n' "$(date -Is)" "$*"; }

command -v qm >/dev/null
command -v qemu-img >/dev/null
command -v curl >/dev/null

mkdir -p "$WORKDIR"
cd "$WORKDIR"

if [[ ! -f "$IMAGE_PATH" ]]; then
  log "Downloading ${IMAGE_URL} (if DNS fails on PVE, scp the qcow2 here from a workstation)"
  curl -fL --retry 3 -o "${IMAGE_PATH}.partial" "$IMAGE_URL"
  mv "${IMAGE_PATH}.partial" "$IMAGE_PATH"
else
  log "Reusing cached image ${IMAGE_PATH}"
fi
qemu-img info "$IMAGE_PATH" | head -20

if qm status "$VMID" &>/dev/null; then
  log "VMID ${VMID} already exists — refusing to overwrite (destroy manually if rebuild intended)"
  qm config "$VMID" | head -30
  exit 1
fi

log "Creating VM ${VMID} (${NAME})"
qm create "$VMID" \
  --name "$NAME" \
  --memory "$MEMORY_MB" \
  --cores "$CORES" \
  --sockets 1 \
  --cpu "x86-64-v2-AES" \
  --ostype l26 \
  --agent "enabled=1,fstrim_cloned_disks=1" \
  --scsihw virtio-scsi-single \
  --net0 "virtio,bridge=${BRIDGE},firewall=0" \
  --serial0 socket \
  --vga serial0 \
  --boot order=scsi0 \
  --tags "cloud-init;debian;kubernetes;template;terraform"

log "Importing disk → ${NODE_STORAGE}"
qm importdisk "$VMID" "$IMAGE_PATH" "$NODE_STORAGE" --format qcow2

# After importdisk, unused disk is typically unused0 → attach as scsi0
DISK_REF="$(qm config "$VMID" | awk -F': ' '/^unused0:/{print $2; exit}')"
if [[ -z "$DISK_REF" ]]; then
  log "ERROR: importdisk did not produce unused0"
  qm config "$VMID"
  exit 1
fi

qm set "$VMID" \
  --scsi0 "${DISK_REF},discard=on,iothread=1" \
  --ide2 "${NODE_STORAGE}:cloudinit" \
  --ciuser "$CIUSER" \
  --ipconfig0 ip=dhcp \
  --nameserver 172.16.0.1 \
  --searchdomain k8s.oldtimers.lab

# qm resize over NFS often times out; grow with qemu-img then fix conf size=
DISK_FILE="$(qm config "$VMID" | awk -F'[:,]' '/^scsi0:/{gsub(/.*\//,"",$2); print "/mnt/pve/'"$NODE_STORAGE"'/images/'"$VMID"'/" $2; exit}')"
DISK_FILE="${DISK_FILE%%,*}"
if [[ -f "$DISK_FILE" ]]; then
  log "Resizing ${DISK_FILE} → ${DISK_GB}G via qemu-img"
  qemu-img resize -f qcow2 --preallocation=metadata "$DISK_FILE" "${DISK_GB}G"
  qm set "$VMID" --scsi0 "$(qm config "$VMID" | awk -F': ' '/^scsi0:/{print $2; exit}' | sed -E "s/size=[0-9]+G/size=${DISK_GB}G/")" 2>/dev/null \
    || perl -i -pe "s/(scsi0:.*size=)[0-9]+G/\${1}${DISK_GB}G/" "/etc/pve/qemu-server/${VMID}.conf"
else
  log "WARN: disk file not found for resize; trying qm resize"
  qm resize "$VMID" scsi0 "${DISK_GB}G" || true
fi

log "Converting to template (NFS may warn on chattr +i — non-fatal)"
qm template "$VMID" || true

# Ensure template flag stuck even if chattr warned
if ! grep -q '^template: 1' < <(qm config "$VMID"); then
  log "WARN: template flag missing; setting via config"
  echo "template: 1" >> "/etc/pve/qemu-server/${VMID}.conf"
fi

log "Done. Template config:"
qm config "$VMID"
log "Clones: Terraform manage=true with template_vm_id=${VMID} / template_node=$(hostname -s)"

# k8s-ha stack

Kubernetes virtual infrastructure on `pvecm-oldtimers`: kube-vip API VIP, single control plane on `pve-001` `local-lvm` (`k8s-cp-01`), and a PVE-HA worker pool on keeper-free nodes (`pve-003`, `pve-004`).

| | |
|--|--|
| Working dir | `stacks/k8s-ha/infra` |
| Default | `manage=false` (fixture / stub plan) |
| Facts | `spoke_contract.k8s` from hub / fixture |
| S3 state | `clients/k8s-ha/lab/terraform.tfstate` |
| Docs | [docs/K8S-HA.md](../../docs/K8S-HA.md) · [docs/ATLANTIS.md](../../docs/ATLANTIS.md) |

## CI / Atlantis

| Event | Action |
|-------|--------|
| PR → main (k8s-ha paths) | validate + fixture plan + live plan |
| Deploy | PR comment `terraformer apply` (alias `atlantis apply`) — merges, then live apply on `main` |
| Break-glass | `gh workflow run dispatch-apply.yml -f client_id=k8s-ha -f command=apply` |

Secrets (repo): `AWS_TF_STATE_ACCESS_KEY_ID`, `AWS_TF_STATE_SECRET_ACCESS_KEY`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_ENDPOINT`, and for snippet SSH either `PROXMOX_SSH_PRIVATE_KEY` + `PROXMOX_SSH_PUBLIC_KEY` **or** a runner-owned `~/.ssh/id_ed25519` (+ `.pub`). Do not leave the private key `root:root` mode 600 under the runner user's home.

```bash
# Fixture stub plan (no Proxmox create):
make k8s-ha-plan

# Or manually:
cd stacks/k8s-ha/infra
terraform init -backend=false
terraform plan -var='use_fixture=true' -var='use_remote_state=false' -var='manage=false'
```

Render Ansible inventory (fixture or state):

```bash
./stacks/k8s-ha/scripts/render-inventory.sh
```

Bootstrap after live apply: [docs/K8S-BOOTSTRAP.md](../../docs/K8S-BOOTSTRAP.md).

## PVE node preflight (scale / apply gate)

Before `manage=true` apply or adding workers, require placement nodes online:

```bash
./stacks/k8s-ha/scripts/preflight-pve-nodes.sh              # all pve_node values in fixture k8s maps
./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --skip-nodes pve-003   # temp: omit a peer
./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --require-all
./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --wait 600   # poll after WoL
```

Uses `PROXMOX_VE_*`, `PVE_*`, or Cursor `mcp.json` `proxmox-ve-mcp` / `proxmox-ve` env (never prints the token).
Wake offline peers from **papita-proxmox-lab**:

```bash
./deploy/proxmox.sh start-cluster -ip pve-cluster-endpoint.tailnet.example.ts.net
```

Each peer needs `/etc/pve/nodes/<name>/config` → `wakeonlan: <MAC>` (set by `setup-pve-node` / `pvenode config set --wakeonlan`). Missing MAC = API cannot wake that node (manual power-on, then set MAC). WoL can still fail if BIOS/NIC WoL is off or the host is hard-powered-off.

Worker “autoscaling” remains Terraform `workers` map + join — this script is the online-node trigger so apply does not target offline hypervisors.

### Architecture / sizing

Canonical design: **[docs/K8S-ARCHITECTURE.md](../../docs/K8S-ARCHITECTURE.md)** — kube-vip API VIP (no LB VMs), `1× CP` (`4c/4G` on `pve-001` `local-lvm`), and **`2× 20 GiB` PVE-HA workers** on `pve-003` + `pve-004` (`full` default); `energy-save` keeps `worker-01` only when `pve-004` is intentionally offline.

```bash
./stacks/k8s-ha/scripts/scale-capacity.sh out --apply
./stacks/k8s-ha/scripts/scale-capacity.sh in --apply --power-off-peers
```

Template **9000** = Debian 13 genericcloud on `truenas-nfs-main`. Rebuild:

```bash
# If PVE lacks outbound DNS, download on workstation then:
#   scp debian-13-genericcloud-amd64.qcow2 root@pve-…:/var/tmp/papita-cloud-template/
ssh root@pve-cluster-endpoint.tailnet.example.ts.net 'bash -s' \
  < stacks/k8s-ha/scripts/build-debian-cloud-template.sh
```

## First-time S3 state (existing local guests)

If VMs were created with local state, migrate **once** before the first Atlantis apply (avoids recreate of existing VMIDs `242` / `245`–`246`):

```bash
cd stacks/k8s-ha/infra
cp -f backend.hcl.example backend.hcl
printf '%s\n' 'terraform {' '  backend "s3" {}' '}' > backend.generated.tf
# AWS_* creds in env (AWS_PROFILE or env vars)
terraform init -migrate-state -backend-config=backend.hcl
terraform plan -var='use_fixture=false' -var='use_remote_state=true' -var='manage=true' -parallelism=1
```

Operator live apply (prefer Atlantis):

```bash
export TF_VAR_manage=true
export TF_VAR_ssh_public_key_file=/home/nkwn/.ssh/id_ed25519.pub
export TF_VAR_proxmox_ssh_private_key_file=/home/nkwn/.ssh/id_ed25519
# source .secrets/proxmox-tf.env → TF_VAR_proxmox_*
terraform apply -parallelism=1   # NFS clones serialize better
```

Operator SSH for snippets: `~/.ssh/papita_proxmox_tf` (distributed to PVE nodes).

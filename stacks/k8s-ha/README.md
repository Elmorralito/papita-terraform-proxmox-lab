# k8s-ha stack

Kubernetes HA virtual infrastructure on `pvecm-oldtimers`: API LB pair, three stacked-etcd control planes, and a scalable worker pool.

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
| Deploy | PR comment `atlantis apply` — merges, then live apply on `main` |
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

## First-time S3 state (existing local guests)

If VMs were created with local state, migrate **once** before the first Atlantis apply (avoids recreate of VMIDs 240–246):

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

# Integration: spokes → papita-terraform-proxmox-lab

## Boundary

| Repo                 | Owns                                                                             |
| -------------------- | -------------------------------------------------------------------------------- |
| `papita-proxmox-lab` | Node bootstrap, corosync/QDevice, NFS/`pvesm` attach, HA scripts, MCP            |
| **this repo**        | Declarative cluster facts, future guest modules, remote state for other projects |

Do not recreate existing infra guests (VMID 100/101) from Terraform in MVP.

## Hub root

Path: `envs/lab`

```bash
make init validate plan
make apply   # local state only; see docs/STATE.md for S3/MinIO
```

Provider is pinned (`bpg/proxmox` in `versions.tf`) for later guest work — not configured until a `proxmox_*` resource exists. Commit `envs/lab/.terraform.lock.hcl`.

## Outputs for spokes

Primary: **`spoke_contract`** (`contract_version = "1"`)

| Field               | Meaning                                        |
| ------------------- | ---------------------------------------------- |
| `contract_version`  | Bump when breaking spoke fields                |
| `cluster_name`      | `pvecm-oldtimers`                              |
| `entry_node`        | `pve-001`                                      |
| `nodes`             | ring0 map                                      |
| `network`           | CIDRs + `vmbr0`/`vmbr1`                        |
| `storage_ids.main`  | `truenas-nfs-main` (HA disks)                  |
| `storage_ids.media` | `truenas-nfs-media`                            |
| `storage_ids.logs`  | `truenas-nfs-logs`                             |
| `storage_local`     | `local-lvm` / `local`                          |
| `qdevice`           | `172.16.0.99` (not TrueNAS)                    |
| `ha_group`          | `papita-ha`                                    |
| `ha_disk_storage`   | `truenas-nfs-main`                             |
| `default_bridge`    | `vmbr0`                                        |
| `vmid_bands`        | infra 100–199 (100/101 reserved), apps 200–899 |
| `live_reconciled`   | `false` until MCP confirm                      |

Also exported at root: `unmanaged_guests`, `truenas`, `ha`, `qdevice`, `storage_local`, `meta`.

## Multi-repo integrator (hooks / CI)

For connecting client app repos (e.g. save-ma-money, Piggies) via reusable workflows and optional `repository_dispatch`, see:

- [ARCHITECTURE-INTEGRATOR.md](./ARCHITECTURE-INTEGRATOR.md) — hybrid design
- [ROADMAP-INTEGRATOR.md](./ROADMAP-INTEGRATOR.md) — Phase 0–4 execution plan

### Phase 1 onboarding (client)

1. Add `.papita/iac.yaml` and vendor hub `connectors/iac.schema.json` → `.papita/iac.schema.json` (private hub; raw GitHub URLs 404 without auth).
2. Add thin `infra/` root (see `examples/consumer-app/infra`).
3. Copy `connectors/client-caller.workflow.yml` → `.github/workflows/papita-iac.yml` and set `client_id` (fixture plan only).
4. Copy `connectors/client-after-plan.workflow.yml` → `.github/workflows/papita-after-plan.yml` and set default `client_id` (or repo variable `PAPITA_CLIENT_ID`).
5. Client secret **`PAPITA_HUB_DISPATCH_TOKEN`**: fine-grained PAT that can create `repository_dispatch` on this hub only (no MinIO/Proxmox keys in the client).
6. Call hub reusable workflow with **`use_fixture: true` only**. Live MinIO/Proxmox Terraform is **not** allowed from clients.

Hub self-test: `.github/workflows/integrator-smoke.yml`.

### Live plan / apply (hub only)

All live Terraform (remote state, Proxmox guest create) runs in **this** repo on `papita-lab`:

| Trigger                                             | Workflow                                                                                                                      |
| --------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| **Client fixture plan succeeds** on `main`/`master` | Client `papita-after-plan.yml` (`workflow_run`) → `repository_dispatch` → hub `dispatch-apply.yml` (**live plan** by default) |
| Operator UI / `gh workflow run`                     | `.github/workflows/dispatch-apply.yml` (`workflow_dispatch`)                                                                  |
| Manual from client                                  | `papita-after-plan.yml` `workflow_dispatch` (`hub_event=plan\|apply`)                                                         |

**Chain:** `papita-iac` (fixture) → success on main → `papita-after-plan` → hub `papita-iac-plan` → live plan on `papita-lab`.

**Apply** is opt-in: set client variable `PAPITA_HUB_EVENT=apply` (plus `PAPITA_MANAGE` / `PAPITA_CLONE_VMID`), or run hub/client `workflow_dispatch` with `command=apply` / `hub_event=apply`. Do not auto-apply on pull_request.

**Hub secrets:** `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, `PROXMOX_VE_API_TOKEN`, `PAPITA_CLIENT_READ_TOKEN` (contents:read on private clients).

Example (hub operator, bypass client):

```bash
gh workflow run dispatch-apply.yml \
  -R Elmorralito/papita-terraform-proxmox-lab \
  -f repository=Elmorralito/Piggies-VetPharma-Track \
  -f client_id=piggies-vetpharma-track \
  -f ref=main \
  -f command=plan \
  -f manage=false
# When ready to create vp-lab:
#   -f command=apply -f manage=true -f clone_vmid=<TEMPLATE_VMID>
```

### PR merge gate (plan only)

See [CI.md](./CI.md). PRs to `main` must pass `fmt-validate`, fixture example plans, and hub MinIO plan on the `papita-lab` runner. **No apply on pull_request.**

### Consumer pattern (this repo)

```bash
make schema-check
make consumer-plan   # fixture mode — no MinIO required
```

Live hub contract (Tailscale + MinIO):

```bash
cd examples/consumer-app/infra
export AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=…
terraform init -backend=false
terraform plan -var='use_fixture=false' -var='use_remote_state=true'
```

## Reconcile after Tailscale / mcp.json restore

1. Fix `PVE_HOST` and `TRUENAS_API_KEY` in `~/.cursor/mcp.json`.
2. Confirm with proxmox-ve + truenas MCP.
3. Diff against `modules/cluster-facts/main.tf`.
4. Update locals if needed; then:

```bash
cd envs/lab
terraform apply -var='live_reconciled=true' -var='last_verified=YYYY-MM-DD'
# or copy terraform.tfvars.example → terraform.tfvars
```

## Non-goals (stay in ops repo)

QDevice, softdog, `pvecm`, TrueNAS pool/NIC/reboot, node OS setup.

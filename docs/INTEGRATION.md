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
make apply   # local state only; see docs/STATE.md for S3
```

Provider is pinned (`bpg/proxmox` in `versions.tf`) for later guest work — not configured until a `proxmox_*` resource exists. Commit `envs/lab/.terraform.lock.hcl`.

## Outputs for spokes

Primary: **`spoke_contract`** (`contract_version = "1"`)

| Field               | Meaning                                                            |
| ------------------- | ------------------------------------------------------------------ |
| `contract_version`  | Bump when breaking spoke fields                                    |
| `cluster_name`      | `pvecm-oldtimers`                                                  |
| `entry_node`        | `pve-001`                                                          |
| `nodes`             | ring0 map                                                          |
| `network`           | CIDRs + `vmbr0`/`vmbr1`                                            |
| `storage_ids.main`  | `truenas-nfs-main` (HA disks)                                      |
| `storage_ids.media` | `truenas-nfs-media`                                                |
| `storage_ids.logs`  | `truenas-nfs-logs`                                                 |
| `storage_local`     | `local-lvm` / `local`                                              |
| `qdevice`           | `172.16.0.99` (not TrueNAS)                                        |
| `ha_group`          | `papita-ha` (legacy label; unused on PVE 9+)                       |
| `ha_nodes`          | sorted keys of `nodes` (currently `pve-001`, `pve-003`, `pve-004`) |
| `ha_disk_storage`   | `truenas-nfs-main`                                                 |
| `default_bridge`    | `vmbr0`                                                            |
| `vmid_bands`        | infra 100–199 (100/101 reserved), apps 200–899                     |
| `k8s`               | Planned HA K8s topology + ops blockers ([K8S-HA.md](./K8S-HA.md))  |
| `live_reconciled`   | `false` until MCP confirm                                          |

Also exported at root: `unmanaged_guests`, `truenas`, `ha`, `qdevice`, `storage_local`, `meta`.

## Multi-repo integrator (hooks / CI)

For connecting client app repos (e.g. save-ma-money, Piggies) via reusable workflows and optional `repository_dispatch`, see:

- [ARCHITECTURE-INTEGRATOR.md](./ARCHITECTURE-INTEGRATOR.md) — hybrid design (Proxmox guests)
- [HELM-INTEGRATOR.md](./HELM-INTEGRATOR.md) — **push** Helm onto `k8s-ha` (Environment-gated)
- [ROADMAP-INTEGRATOR.md](./ROADMAP-INTEGRATOR.md) — Phase 0–4 execution plan

### Phase 1 onboarding (client)

1. Add `.papita/iac.yaml` and vendor hub `connectors/iac.schema.json` → `.papita/iac.schema.json` (private hub; raw GitHub URLs 404 without auth).
2. Add thin `infra/` root in the **client** repo (mirror `stacks/misc-core/infra` layout: providers, versions, fixture contract).
3. Copy `connectors/client-caller.workflow.yml` → `.github/workflows/papita-iac.yml` and set `client_id` (fixture plan only).
4. Copy `connectors/client-after-plan.workflow.yml` → `.github/workflows/papita-after-plan.yml` and set default `client_id` (or repo variable `PAPITA_CLIENT_ID`).
5. Client secret **`PAPITA_HUB_DISPATCH_TOKEN`**: fine-grained PAT that can create `repository_dispatch` on this hub only (no AWS state/Proxmox keys in the client).
6. Call hub reusable workflow with **`use_fixture: true` only**. Live Proxmox Terraform with AWS S3 state is **not** allowed from clients.

Hub self-test: `.github/workflows/integrator-smoke.yml`.

### Live plan / apply (hub only)

All live Terraform (remote state, Proxmox guest create) runs in **this** repo on `papita-lab`.

**Cross-repo hook (automated):**

```text
Client papita-iac (fixture plan, ubuntu)
        │ success on main/master
        ▼
Client papita-after-plan (workflow_run)
        │ repository_dispatch  (client_id + sha only)
        │ secret: PAPITA_HUB_DISPATCH_TOKEN
        ▼
Hub dispatch-apply.yml
        │ resolve connectors/clients.registry.yaml
        │   → repository, clone_vmid, manage
        ▼
  papita-iac-plan  → live plan on papita-lab
  papita-iac-apply → Environment papita-lab-apply → terraform apply (guest create)
```

| Trigger                                      | What runs                                                                          |
| -------------------------------------------- | ---------------------------------------------------------------------------------- |
| Fixture plan succeeds on client `main`       | Hub **live plan** (default)                                                        |
| Client var `PAPITA_AUTO_APPLY=true`          | Same hook sends **apply** (hub fills `clone_vmid` from registry; Environment gate) |
| Client `workflow_dispatch` `hub_event=apply` | Hub apply                                                                          |
| Hub operator                                 | `gh workflow run dispatch-apply.yml -f client_id=… -f command=apply`               |

**Hub registry** (`connectors/clients.registry.yaml`): maps `client_id` → `repository`, `guest_kind` (`qemu`|`lxc`), `clone_vmid` or `ostemplate` (or `oci_self_pull: true` for module-managed OCI pulls), `apply_manage`, optional `manifest`. Clients never pass Proxmox/AWS state secrets or template IDs.

**In-hub CI stacks** (`connectors/stacks.registry.yaml`): path-triggered validate/plan/apply matrices consumed by `.github/workflows/terraform.yml` (generic `tf-validate` / `tf-plan` / `tf-apply` + live `reusable-iac`).

**Hub secrets:** `AWS_TF_STATE_ACCESS_KEY_ID`, `AWS_TF_STATE_SECRET_ACCESS_KEY`, `PROXMOX_VE_API_TOKEN`, `PROXMOX_VE_ENDPOINT`, `PAPITA_CLIENT_READ_TOKEN`.

**Hub Environment (optional):** on paid plans, add `environment: papita-lab-apply` to the apply job and require reviewers. Free/personal plans can omit it and gate via `PAPITA_AUTO_APPLY` / manual `hub_event=apply` only.

#### Lab template prerequisite

- **QEMU spokes:** apply clones a Proxmox **template** (`clone_vmid`, registry default **9000**).
- **LXC / OCI spokes (misc-core):** either registry `ostemplate` **or** `oci_self_pull: true` (module pulls official postgres OCI into `truenas-nfs-media`).

In-hub stacks deploy via PR comment **`terraformer apply`** ([docs/TERRAFORMER.md](./TERRAFORMER.md)), not push-to-main. Cross-repo clients still use `dispatch-apply.yml`.

### PR merge gate (plan only)

See [CI.md](./CI.md). Prefer required check **`terraform-gate`**. Selected stacks get generic validate + fixture/hub/live plans. **No apply on pull_request.**

### Consumer pattern (this repo)

```bash
make schema-check
make misc-core-plan   # fixture mode — no remote state required
```

Live hub contract (AWS S3 state):

```bash
cd stacks/misc-core/infra
export AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=…
terraform init -backend=false
terraform plan -var='use_fixture=false' -var='use_remote_state=true'
```

## Reconcile after Tailscale / mcp.json restore

1. Fix `PVE_HOST` and `TRUENAS_API_KEY` in `~/.cursor/mcp.json`.
2. Confirm with proxmox-ve + truenas MCP.
3. Diff against `modules/cluster-facts/main.tf`.
4. Update locals if needed. Hub-lab stays Terraformer plan-only, so record the date in
   `modules/cluster-facts` `last_verified` (git is the source of truth). Spokes overlay that
   git date over hub S3 state. Do not apply hub-lab just to refresh `last_verified`.

## Non-goals (stay in ops repo)

QDevice, softdog, `pvecm`, TrueNAS pool/NIC/reboot, node OS setup.

# Integrator architecture — hooks & CI connectors

How `papita-terraform-proxmox-lab` enables owned client repos to declare and deploy IaC on the Papita Proxmox lab without duplicating cluster truth.

Related: [INTEGRATION.md](./INTEGRATION.md) (spoke contract), [STATE.md](./STATE.md) (MinIO backend).

---

## 1. Problem statement

Client apps (e.g. [save-ma-money](https://github.com/Elmorralito/save-ma-money), [Piggies-VetPharma-Track](https://github.com/Elmorralito/Piggies-VetPharma-Track)) need lab capacity: VMs/LXC, bridge/storage defaults, naming/VMID policy. Today those facts live only in this hub (`spoke_contract` + MinIO state). Clients have rich app CI but **no Proxmox Terraform**. The hub must expose a **stable connector** (manifest + reusable GitHub Actions + optional dispatch hook) so any owned repo can request platform assets and run plan/apply against this lab safely.

---

## 2. Research summary (patterns to steal / skip)

| Pattern                                                   | Source (examples)                                                   | Steal                                                                                          | Skip for Papita                        |
| --------------------------------------------------------- | ------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------- | -------------------------------------- |
| Thin caller + central reusable workflow (`workflow_call`) | aws-samples terraform reusable workflow; generic GHA platform repos | Single `uses:` line; version with `@v1`; inputs for dir/env                                    | AWS OIDC / TFC Remote-only assumptions |
| Cross-repo stack trigger                                  | nuvibit `repository_dispatch` / workflow-trigger                    | Hub-orchestrated apply after client signals “infra needed”                                     | Heavy multi-account AWS matrices       |
| Secrets: inherit / org secrets                            | GitHub docs + SO on reusable workflows                              | Org or hub-held MinIO/Proxmox secrets; clients pass none                                       | Duplicating tokens in every client     |
| Hub/spoke remote state                                    | This repo already                                                   | `spoke_contract` + per-client state keys under MinIO                                           | Pointing clients at laptop local state |
| Atlantis / Terraform Cloud                                | Common enterprise                                                   | **Skip** — FOSS policy + dry-run cover PR confidence ([policy/README.md](../policy/README.md)) | Day-1 complexity for 2–3 private repos |

**Homelab constraint:** GitHub-hosted `ubuntu-latest` cannot reach MinIO (`172.16.0.99` / Tailscale) or Proxmox `:8006` unless a **self-hosted runner** (or Tailscale Action + subnet) is on the lab network. Architecture assumes a labeled runner `runs-on: [self-hosted, papita-lab]` for plan/apply that touch state or Proxmox.

---

## 3. Options

| Option                                    | Connect                                                                                | Who runs apply                     | Verdict                                                                                    |
| ----------------------------------------- | -------------------------------------------------------------------------------------- | ---------------------------------- | ------------------------------------------------------------------------------------------ |
| **A. Client calls hub reusable workflow** | `uses: Elmorralito/papita-terraform-proxmox-lab/.github/workflows/reusable-iac.yml@v1` | Self-hosted runner (hub or shared) | **Primary** — matches industry “platform workflow”                                         |
| **B. Client thin TF root only**           | `module` + `terraform_remote_state`; client owns CI                                    | Client CI                          | **Baseline always** — modules/state without GHA                                            |
| **C. Hub receives `repository_dispatch`** | Client webhook/dispatch → hub workflow                                                 | Hub runner                         | **Secondary hook** for “deploy my declared assets” without client holding provider secrets |
| **D. Hybrid (recommended)**               | B for code + A for CI + C for optional hub-owned apply                                 | Split                              | **Adopt**                                                                                  |

**Recommendation: Hybrid D**

1. **Contract (always):** client ships `.papita/iac.yaml` + optional `infra/` thin root that reads hub remote state / modules.
2. **CI connector (A):** reusable workflows in this repo; client has a 10-line caller.
3. **Hook (C):** optional `repository_dispatch` so hub can apply with secrets that never leave this repo / runner.

---

## 4. Target architecture

```mermaid
flowchart TB
  subgraph clients [Client repos]
    SMM[save-ma-money]
    PIG[Piggies-VetPharma-Track]
    MAN[".papita/iac.yaml + infra/"]
    CALL[Caller workflow uses: hub@v1]
    SMM --> MAN
    PIG --> MAN
    MAN --> CALL
  end

  subgraph hub [papita-terraform-proxmox-lab]
    RW[reusable-iac.yml workflow_call]
    DH[dispatch-apply.yml repository_dispatch]
    FACTS[envs/lab spoke_contract]
    MOD[modules/cluster-facts qemu-guest …]
    RW --> MOD
    DH --> MOD
    FACTS --> MOD
  end

  subgraph lab [Lab network]
    RUN[self-hosted runner papita-lab]
    MINIO[MinIO QDevice :9000]
    PVE[Proxmox API :8006]
  end

  CALL -->|workflow_call| RW
  CALL -.->|optional dispatch| DH
  RW --> RUN
  DH --> RUN
  RUN --> MINIO
  RUN --> PVE
  FACTS --> MINIO
```

**State keys**

| Stack        | MinIO key                                     |
| ------------ | --------------------------------------------- |
| Hub backbone | `proxmox-lab/lab/terraform.tfstate`           |
| Client env   | `clients/<client_id>/<env>/terraform.tfstate` |

Example: `clients/save-ma-money/lab/terraform.tfstate`.

---

## 5. Contracts

### 5.1 Client manifest — `.papita/iac.yaml`

```yaml
apiVersion: papita.izkolabs/v1
kind: WorkloadRequest
metadata:
  client_id: save-ma-money # stable; used in state key + tags
  env: lab # lab | staging | prod (lab first)
spec:
  hub_ref: Elmorralito/papita-terraform-proxmox-lab@v1
  assets:
    - type: qemu_guest
      name: smm-api
      vmid: 210 # must fall in spoke_contract.vmid_bands.apps
      cores: 2
      memory_mb: 4096
      disk_gb: 40
      storage: main # maps to storage_ids.main
      bridge: default # → default_bridge
      tags: [project-save-ma-money, role-api]
  # future: dns_record, nfs_mount, … (oci_lxc_guest: see stacks/misc-core)
```

Validation rules (hub workflow / later OPA):

- `client_id` kebab-case, unique
- `vmid` ∈ apps band (200–899); not colliding with `unmanaged_guests`
- `storage: main` → NFS HA path; `local` only if explicitly allowed
- `tags` Proxmox-safe (`^[A-Za-z0-9][A-Za-z0-9._-]*$`); use `project-foo` not `project=foo`

### 5.2 Reusable workflow API (`workflow_call`)

**Inputs:** `client_id`, `env`, `working_directory` (default `infra`), `command` (`validate` | `plan` | `apply`), `hub_ref` (default pin).

**Secrets (prefer hub/org, not client):** `MINIO_ACCESS_KEY`, `MINIO_SECRET_KEY`, `PROXMOX_VE_API_TOKEN` (when guests exist).

**Outputs:** plan artifact path, `spoke_contract_version`, apply result summary.

### 5.3 Dispatch hook payload

```json
{
  "event_type": "papita-iac-apply",
  "client_payload": {
    "client_id": "piggies-vetpharma-track",
    "env": "lab",
    "repository": "Elmorralito/Piggies-VetPharma-Track",
    "ref": "main",
    "sha": "<commit>",
    "working_directory": "infra",
    "manage": true,
    "clone_vmid": "9000"
  }
}
```

Hub clones client at `sha` (or `ref`), reads `.papita/iac.yaml`, runs thin `infra/` root on `papita-lab` with hub credentials.

---

## 6. Proposed hub repo layout (phased)

```text
.github/workflows/
  terraform.yml                 # existing hub self-check
  reusable-iac.yml              # workflow_call (MVP)
  reusable-iac-validate.yml     # optional split
  dispatch-apply.yml            # repository_dispatch (phase 2)
connectors/
  client-caller.workflow.yml    # copy-paste template for clients
  iac.schema.json               # JSON Schema for .papita/iac.yaml
docs/
  ARCHITECTURE-INTEGRATOR.md    # this file
  ROADMAP-INTEGRATOR.md         # execution plan
  INTEGRATION.md                # existing contract
modules/
  cluster-facts/                # exists
  qemu-guest/                   # phase 1
  misc-core/                    # OCI postgres composed module
stacks/
  misc-core/                    # in-hub stack root (.papita + infra)
```

---

## 7. Pilot choice

| Client                  | Fit             | Why                                                                                                       |
| ----------------------- | --------------- | --------------------------------------------------------------------------------------------------------- |
| **save-ma-money**       | **First pilot** | Mature CI culture; `environments/` + `modules/` already; clear need for a durable lab host beyond compose |
| Piggies-VetPharma-Track | Second          | Compose/modules app; smaller infra ask once pattern proven                                                |

Neither client has Proxmox TF today — pilot adds thin `infra/` + caller only, no rewrite of app pipelines.

---

## 8. Open questions

1. **Self-hosted runner host** — workstation Tailscale, a PVE guest, or the QDevice Pi (avoid overloading QDevice; prefer small LXC/VM)?
2. **Who holds apply authority** — **Hub only** via `dispatch-apply.yml` (`repository_dispatch` / `workflow_dispatch`). Clients run fixture plan; they must not call live `use_fixture=false` or `command=apply` on the reusable workflow.
3. **VMID allocation** — manual in manifest vs hub registry file/PR?
4. **MinIO creds** — rotate off `raspi_admin`; use scoped IAM user + org secret?
5. **Public vs private reusable workflows** — private repos need same-org access settings for `uses:`.

---

## 9. Non-goals

- Replacing `papita-proxmox-lab` bootstrap/HA/NFS scripts
- Managing pfSense / QDevice / TrueNAS pools from client pipelines
- Recreating guests 100/101
- Atlantis/TFC on day one (PR confidence = plan + apply dry-run + FOSS policy; sandbox apply superseded — [SANDBOX-PR-APPLY.md](./SANDBOX-PR-APPLY.md))

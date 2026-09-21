# Example spoke client for the Papita Terraform hub.

| Path | Role |
|------|------|
| `.papita/iac.yaml` | WorkloadRequest manifest (schema: `connectors/iac.schema.json`) |
| `infra/` | Thin Terraform root (qemu-guest stub + spoke_contract) |
| `infra/spoke_contract.fixture.json` | Offline hub contract for CI |

```bash
# From repo root (fixture mode — no MinIO):
make consumer-plan

# Against live hub state (Tailscale + MinIO creds):
cd examples/consumer-app/infra
export AWS_ACCESS_KEY_ID=… AWS_SECRET_ACCESS_KEY=…
terraform init -backend=false
terraform plan -var='use_fixture=false' -var='use_remote_state=true'
```

Client CI template: `connectors/client-caller.workflow.yml`.

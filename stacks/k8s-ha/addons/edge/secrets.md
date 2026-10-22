# Out-of-band Secrets (never commit values)

Create in namespace `envoy-gateway-system` (or the Gateway namespace you choose):

| Secret                | Keys                                 | Source                                                                                       |
| --------------------- | ------------------------------------ | -------------------------------------------------------------------------------------------- |
| `origin-verify`       | `value`                              | Same as Terraform `origin_verify_secret` / `.secrets/origin_verify_agroinversionesrbsas.txt` |
| `cognito-client`      | `client-secret`                      | `terraform output -raw cognito_client_secret` (aws-edge)                                     |
| `route53-certmanager` | `access-key-id`, `secret-access-key` | IAM user `papita-certmanager` access key (out of band)                                       |

Example (local only):

```bash
kubectl -n envoy-gateway-system create secret generic origin-verify \
  --from-literal=value="$(cat ../../../.secrets/origin_verify_agroinversionesrbsas.txt)"

kubectl -n envoy-gateway-system create secret generic cognito-client \
  --from-literal=client-secret="$(cd ../../../aws-edge/infra && terraform output -raw cognito_client_secret)"
```

Rotate CloudFront + this Secret **together**.

# External Secrets Operator (`k8s-ha` Addon)

Syncs Kubernetes `Secret`s from **AWS SSM Parameter Store** (`Standard` tier, `$0/mo`, region `us-east-2`) under `/papita/lab/*`.

Locked decision: [`docs/research/argocd-gitops-and-topology-redesign.md`](../../../docs/research/argocd-gitops-and-topology-redesign.md) (§4.8, §9 #3).

## Prerequisites

1. Apply `stacks/aws-bootstrap/infra` so `papita-boundary` allows `ssm:GetParameter*` + `kms:Decrypt` and IAM user `papita-eso` exists.
2. Create an IAM access key for `papita-eso` out-of-band (OIDC roles are disabled on the AWS Free plan; review plan expiry `2027-04-19`).
3. Create the bootstrap Secret in `external-secrets`:

```bash
kubectl create namespace external-secrets --dry-run=client -o yaml | kubectl apply -f -
kubectl -n external-secrets create secret generic aws-ssm-creds \
  --from-literal=access-key="<PAPITA_ESO_ACCESS_KEY_ID>" \
  --from-literal=secret-access-key="<PAPITA_ESO_SECRET_ACCESS_KEY>"
```

## Install / Upgrade

```bash
./stacks/k8s-ha/addons/external-secrets/bootstrap.sh
```

Verify the `ClusterSecretStore` is `Valid` / `Ready`:

```bash
kubectl get clustersecretstore aws-ssm-lab
```

## Parameter Naming Convention (`Standard` tier only)

Never use `Advanced` tier (`$0.05/mo`) or Secrets Manager (`$0.40/mo`). Keep all values `<= 4 KB` under `/papita/lab/*` in `us-east-2`:

- `/papita/lab/ghcr-pull` (`SecureString`, JSON `.dockerconfigjson`)
- `/papita/lab/piggies/prod/app` (`SecureString`, JSON map of `piggies-vetpharma-app` keys)
- `/papita/lab/piggies/prod/hatchet` (`SecureString`, JSON map of `piggies-hatchet` keys)
- `/papita/lab/piggies/prod/cognito-invite` (`SecureString`, JSON map)
- `/papita/lab/piggies/prod/barely-ai` (`SecureString`, JSON map)
- `/papita/lab/piggies/prod/oauth-state` (`SecureString`, JSON map)
- `/papita/lab/piggies/preprod/*` (same structure for preprod when enabled)

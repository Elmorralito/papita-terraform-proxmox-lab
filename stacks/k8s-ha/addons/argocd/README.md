# Argo CD (`k8s-ha` Addon)

Non-HA **Argo CD `v3.6.4`** (Helm chart `10.20.4`) for GitOps delivery of `Piggies-VetPharma-Track` and future lab apps.

Locked design: [`docs/research/argocd-gitops-and-topology-redesign.md`](../../../docs/research/argocd-gitops-and-topology-redesign.md) (§4.5–§4.9, §9 #4).

## Bootstrap

```bash
./stacks/k8s-ha/addons/argocd/bootstrap.sh
```

`bootstrap.sh` creates the `argocd` namespace, generates a self-signed `argocd-tls` Secret if absent, installs/upgrades the pinned `argo/argo-cd` chart (`values.yaml`), and applies `ingress.yaml` (`https://argocd.lab.papita`, LAN/Tailscale only via `ingress-nginx` `172.16.30.50`) and `projects/papita-apps.yaml`.

## GitHub App Repo Credentials (Out-of-Band)

Create one dedicated GitHub App owned by `Elmorralito` (`Contents: Read-only`) installed on `papita-terraform-proxmox-lab` and `Piggies-VetPharma-Track`, then create the `repo-creds` Secret:

```bash
kubectl -n argocd create secret generic github-elmorralito-creds \
  --from-literal=type=git \
  --from-literal=url=https://github.com/Elmorralito \
  --from-literal=githubAppID="<APP_ID>" \
  --from-literal=githubAppInstallationID="<INSTALLATION_ID>" \
  --from-file=githubAppPrivateKey="<PATH_TO_PEM>"
kubectl -n argocd label secret github-elmorralito-creds \
  argocd.argoproj.io/secret-type=repo-creds
```

## Applying Applications (Opt-In)

- **Preprod (Phase 1 — only after preprod Postgres recovery is approved):**
  `kubectl apply -f stacks/k8s-ha/addons/argocd/apps/piggies-preprod.yaml`
- **Prod (Phase 2 — manual sync on `main`):**
  `kubectl apply -f stacks/k8s-ha/addons/argocd/apps/piggies-prod.yaml`

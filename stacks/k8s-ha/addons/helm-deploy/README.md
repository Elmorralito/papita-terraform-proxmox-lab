# Push-based Helm deploy addons (namespace RBAC + CoreDNS host docs)

| File | Purpose |
|------|---------|
| `rbac-piggies.yaml` | Namespace `piggies-vetpharma` + SA `github-deploy-piggies` + Role (explicit Helm resources; no namespace `*` / NetworkPolicy) |
| `coredns-piggies-hosts.yaml` | Source of truth for `piggies.lab.papita` → `172.16.30.50` |

## Apply RBAC

```bash
kubectl apply -f stacks/k8s-ha/addons/helm-deploy/rbac-piggies.yaml
```

## CoreDNS

Add to the cluster CoreDNS `hosts` plugin (same pattern as api/ingress lab hosts):

```
172.16.30.50 piggies.lab.papita
172.16.30.50 piggies-preprod.lab.papita
```

Then restart CoreDNS. Prefer in-cluster CoreDNS over pfSense for lab MVP.

## Hub secret

Create a kubeconfig that can act as `github-deploy-piggies` (or cluster-admin temporarily for bootstrap) and set Actions secret **`PAPITA_K8S_KUBECONFIG`** on `papita-terraform-proxmox-lab`.

Also create GitHub Environment **`papita-lab-helm`** with required reviewers.

## Related

- `connectors/helm.clients.registry.yaml`
- `.github/workflows/reusable-helm.yml`
- `.github/workflows/dispatch-helm-deploy.yml`
- `docs/HELM-INTEGRATOR.md`

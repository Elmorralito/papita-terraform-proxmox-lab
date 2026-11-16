# Platform addons (P2) — MetalLB, Ingress, NFS CSI

Out-of-band manifests for `stacks/k8s-ha` after kubeadm bootstrap
([K8S-BOOTSTRAP.md](../../../docs/K8S-BOOTSTRAP.md)).

| Component | Address / path | Notes |
|-----------|----------------|--------|
| MetalLB pool | `172.16.30.50–.59` | Application LBs only — **never** API VIP `.10` |
| Ingress VIP | `172.16.30.50` | nginx Ingress `LoadBalancer` via MetalLB (LAN only) |
| API VIP | `172.16.30.10` | kube-vip ARP (`addons/kube-vip/`) — LE via `status.hostIP` |
| Public edge | `addons/edge/` | Envoy Gateway + Cognito/OIDC + origin-verify; internet via Tailscale `tag:k8s-public-gw` (Option H). Optional LAN `.51` |
| NFS CSI | TrueNAS `172.16.0.100` | Separate export under `/mnt/main_data_storage/k8s-csi` |
| Helm deploy RBAC | `addons/helm-deploy/` | Push integrator namespaces / CoreDNS host docs |
| Orchestrator (Hatchet Lite) | `addons/orchestrator/` | Shared control plane for Piggies #171–#175 (+ future lab apps); LAN UI `orchestrator.lab.papita` |
| Slow-disk CP patch | `../scripts/patch-cp-slow-storage.sh` | Live etcd/apiserver timeouts + CNI symlink for NFS guests |

## Apply (live cluster)

From `k8s-cp-01` (or any admin kubeconfig):

```bash
kubectl apply -f metallb-pool.yaml
kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.14.9/config/manifests/metallb-native.yaml
# wait for metallb-system controller, then:
kubectl apply -f metallb-pool.yaml

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/cloud/deploy.yaml
kubectl apply -f ingress-nginx-metallb.yaml

# Optional NFS dynamic provisioning (see nfs-csi.md — helm, not kubectl apply)
# follow stacks/k8s-ha/addons/nfs-csi.md
```

## Validation

```bash
kubectl -n metallb-system get pods
kubectl -n ingress-nginx get svc ingress-nginx-controller   # EXTERNAL-IP = 172.16.30.50
kubectl get sc
```

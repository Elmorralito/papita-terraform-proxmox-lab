# kube-vip (API VIP)

Replaces dedicated HAProxy/Keepalived LB VMs (240/241). ARP mode announces `172.16.30.10` from a control-plane node.

```bash
# After kubeadm init (controlPlaneEndpoint = api.k8s.oldtimers.lab:6443 → .10)
export KV_VIP=172.16.30.10
export KV_INTERFACE=eth0   # confirm guest NIC name
kubectl apply -f stacks/k8s-ha/addons/kube-vip/kube-vip-ds.yaml
```

`KUBERNETES_SERVICE_HOST` is set from `status.hostIP` (not `127.0.0.1`). Loopback fails TLS
verification because kubeadm certSANs list node IPs / VIP / DNS only. Prefer host IP so each
CP talks to its local apiserver over the address that is actually in the cert.

MetalLB still owns **ingress** VIP `172.16.30.50` — do not point kube-vip at that address.

## Degraded single-apiserver mode

If peer apiservers are parked (slow etcd / recovery), pin the DaemonSet to the node that still
serves `:6443`, or kube-vip may elect a leader without a local API and drop the VIP:

```bash
kubectl -n kube-system patch ds kube-vip-ds --type=merge -p \
  '{"spec":{"template":{"spec":{"nodeSelector":{"kubernetes.io/hostname":"k8s-cp-01"}}}}}'
```

Remove the `nodeSelector` once all three apiservers are healthy again.

# kube-vip (API VIP)

Replaces dedicated HAProxy/Keepalived LB VMs (240/241). ARP mode announces `172.16.30.10` from a control-plane node.

```bash
# After kubeadm init (controlPlaneEndpoint = api.k8s.oldtimers.lab:6443 → .10)
export KV_VIP=172.16.30.10
export KV_INTERFACE=eth0   # confirm guest NIC name
kubectl apply -f stacks/k8s-ha/addons/kube-vip/kube-vip-ds.yaml
```

MetalLB still owns **ingress** VIP `172.16.30.50` — do not point kube-vip at that address.

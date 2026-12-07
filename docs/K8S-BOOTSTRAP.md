# Kubernetes bootstrap runbook (kubeadm)

Out-of-band steps after Terraform has created LB / control-plane / worker VMs
(`stacks/k8s-ha` with `manage=true`). Terraform does **not** run `kubeadm`.

Prerequisites and topology: [K8S-HA.md](./K8S-HA.md). Inventory:
`./stacks/k8s-ha/scripts/render-inventory.sh`.

SSH user on guests: **`k8sadmin`** (cloud-init). API VIP (lab): **`172.16.30.10`** via **kube-vip** (not HAProxy LB VMs).
DNS name: **`api.k8s.oldtimers.lab`** → must resolve to the VIP before `kubeadm init`.
Topology / capacity: **[K8S-ARCHITECTURE.md](./K8S-ARCHITECTURE.md)**. After first CP is up: `kubectl apply -f stacks/k8s-ha/addons/kube-vip/`.

---

## 0. Render inventory

```bash
cd /path/to/papita-terraform-proxmox-lab
./stacks/k8s-ha/scripts/render-inventory.sh
# → stacks/k8s-ha/inventory/generated/hosts.yml
```

Optional Ansible check (after VMs are up and SSH keys work):

```bash
ansible -i stacks/k8s-ha/inventory/generated/hosts.yml k8s_control_plane -m ping
```

---

## 1. Terraform live apply (operator)

```bash
# Gate: every placement PVE node must be online (fails on offline peers).
./stacks/k8s-ha/scripts/preflight-pve-nodes.sh
# Temp omit a peer (does not relocate guests — fixture still pins some to that node):
#   ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --skip-nodes pve-003
# If FAIL: from papita-proxmox-lab →
#   ./deploy/proxmox.sh start-cluster -ip pve-cluster-endpoint.tailnet.example.ts.net
# then: ./stacks/k8s-ha/scripts/preflight-pve-nodes.sh --wait 600
# Peers without wakeonlan MAC (e.g. pve-002 historically) need a physical power button,
# then on that node: pvenode config set --wakeonlan "$(cat /sys/class/net/<iface>/address)"

cd stacks/k8s-ha/infra
# supply secrets via env / tfvars — never commit keys
export TF_VAR_manage=true
export TF_VAR_ssh_public_key="$(cat ~/.ssh/id_ed25519.pub)"
# template/snippets already in spoke_contract.k8s (9000 / truenas-nfs-media)
terraform plan
terraform apply   # only when intentional
```

Wait until cloud-init finishes on all guests (`cloud-init status --wait` as `k8sadmin`).
Confirm packages held: `kubelet`, `kubeadm`, `kubectl`, `containerd` (CP/workers);
`haproxy` + `keepalived` (LBs).

---

## 2. VIP / API path checks (before kubeadm)

On either LB (`k8s-lb-01` / `k8s-lb-02`):

```bash
ip -br addr | grep k8sapi || true   # VIP should appear on the master Keepalived node
systemctl is-active haproxy keepalived
sudo haproxy -c -f /etc/haproxy/haproxy.cfg
```

From a host that can reach the LAN (or an LB):

```bash
# VIP present (ICMP optional); TCP 6443 may refuse until apiserver exists — that is OK
ping -c1 172.16.30.10
nc -vz 172.16.30.10 6443 || true
```

Confirm DNS:

```bash
getent hosts api.k8s.oldtimers.lab
# must return 172.16.30.10
```

HAProxy backends list `k8s-cp-01`…`k8s-cp-03` on `:6443`; health checks fail until step 3 — expected.

---

## 3. Initialize first control plane (`k8s-cp-01`)

```bash
ssh k8sadmin@172.16.30.21
sudo cloud-init status --wait
sudo kubeadm init \
  --config /etc/kubernetes/kubeadm-cluster.yaml \
  --upload-certs
```

Securely store:

- admin `kubeconfig` (`/etc/kubernetes/admin.conf`)
- **control-plane join** command (includes certificate key; short-lived)
- **worker join** command

Local kubectl:

```bash
mkdir -p $HOME/.kube
sudo cp -i /etc/kubernetes/admin.conf $HOME/.kube/config
sudo chown "$(id -u):$(id -g)" $HOME/.kube/config
kubectl get nodes
```

Point kubectl at the VIP/DNS endpoint (already in the cluster config SANs). Prefer:

`https://api.k8s.oldtimers.lab:6443`.

---

## 4. Join additional control planes (only in 3-CP HA mode)

Default topology runs a single control plane (`k8s-cp-01`, `.21` on `pve-001` `local-lvm`). If scaling out to 3 CPs (`k8s-cp-02` / `k8s-cp-03`, `.22` / `.23`), run:

```bash
sudo cloud-init status --wait
# paste the control-plane join command from step 3, including --control-plane and --certificate-key
```

Verify:

```bash
kubectl get nodes -o wide
# control-plane node(s) NotReady until CNI
```

Install `kube-vip` before relying on `172.16.30.10:6443`: `kubectl apply -f stacks/k8s-ha/addons/kube-vip/kube-vip-ds.yaml`.

---

## 5. Install CNI (required before Ready)

Choose **one** CNI compatible with `podSubnet` `10.244.0.0/16` (default in the stack).

Example (Flannel — replace with your preferred manifest/Helm chart):

```bash
kubectl apply -f https://github.com/flannel-io/flannel/releases/latest/download/kube-flannel.yml
kubectl get pods -n kube-flannel -o wide
kubectl get nodes   # expect Ready after CNI settles
```

Do not install two overlapping CNIs.

---

## 6. Join workers

On each worker (`k8s-worker-01` …):

```bash
sudo cloud-init status --wait
# paste the worker join command from step 3
```

Scale later: add keys to `spoke_contract.k8s.workers` or `workers_override` → Terraform apply → join with a fresh worker token (`kubeadm token create --print-join-command`).

---

## 7. Smoke checks

```bash
kubectl get nodes -o wide
kubectl -n kube-system get pods
kubectl get --raw='/readyz?verbose'
# from workstation: kubectl --server=https://api.k8s.oldtimers.lab:6443 cluster-info
```

Optional: drain/uncordon one CP and confirm API stays reachable via VIP.

---

## 8. Platform addons (P2)

Manifests live under `stacks/k8s-ha/addons/` (MetalLB pool, ingress VIP pin, NFS CSI notes).

| Component                  | Address                                                   | Notes                                        |
| -------------------------- | --------------------------------------------------------- | -------------------------------------------- |
| MetalLB / external LB pool | `172.16.30.50–.59`                                        | Application ingress only                     |
| Ingress / Gateway          | Service VIP `172.16.30.50`                                | **Never** bind to API VIP `172.16.30.10`     |
| CSI (NFS)                  | TrueNAS `172.16.0.100` → `/mnt/main_data_storage/k8s-csi` | Create export first; see `addons/nfs-csi.md` |

```bash
# MetalLB CRDs + controllers (once), then pool:
kubectl apply -f https://raw.githubusercontent.com/metallb/metallb/v0.14.9/config/manifests/metallb-native.yaml
kubectl apply -f stacks/k8s-ha/addons/metallb-pool.yaml

kubectl apply -f https://raw.githubusercontent.com/kubernetes/ingress-nginx/controller-v1.12.1/deploy/static/provider/cloud/deploy.yaml
kubectl annotate svc -n ingress-nginx ingress-nginx-controller \
  metallb.universe.tf/loadBalancerIPs=172.16.30.50 --overwrite
```

Worker autoscaling remains deferred until the fixed pool is boringly reliable.

---

## Failure notes

| Symptom                                    | Likely cause                                                                                                                    |
| ------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------- |
| VIP never appears                          | kube-vip LE / interface; see `addons/kube-vip/README.md`                                                                        |
| kube-vip `x509` on `127.0.0.1`             | Manifest still points LE at loopback — re-apply hostIP kube-vip DS                                                              |
| `kubeadm init` cert SAN errors             | DNS/VIP mismatch vs cloud-init `kubeadm-cluster.yaml`                                                                           |
| etcd `slow fdatasync` / elections          | NFS guest disks — etcd timeouts 2000/20000 + `--etcd-healthcheck-timeout=15s` (cloud-init + `scripts/patch-cp-slow-storage.sh`) |
| Pods `ContainerCreating` / flannel missing | Debian containerd `bin_dir` — must be `/opt/cni/bin` (or `/usr/lib/cni` → `/opt/cni/bin`)                                       |
| Nodes NotReady forever                     | CNI missing or wrong pod CIDR                                                                                                   |
| Join token expired                         | `kubeadm token create --print-join-command` (+ new cert key for CP joins)                                                       |
| HAProxy backends DOWN after init           | Legacy path only; lab uses kube-vip for API VIP                                                                                 |

Live cluster retune (existing guests; cloud-init already applied):

```bash
./stacks/k8s-ha/scripts/patch-cp-slow-storage.sh
kubectl apply -f stacks/k8s-ha/addons/kube-vip/kube-vip-ds.yaml
```

Rollback of VMs is Terraform destroy of the stack; full etcd disaster recovery is **not** automated here.

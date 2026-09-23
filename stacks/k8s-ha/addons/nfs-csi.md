# NFS CSI — live lab path (TrueNAS)

TrueNAS dataset + share (created 2026-09-23):

- Dataset: `main_data_storage/k8s-csi`
- Mount: `/mnt/main_data_storage/k8s-csi`
- Networks: `172.16.0.0/16`
- Server: `172.16.0.100`

Helm (on a control-plane node with kubectl):

```bash
helm repo add nfs-subdir-external-provisioner \
  https://kubernetes-sigs.github.io/nfs-subdir-external-provisioner
helm upgrade --install nfs-csi nfs-subdir-external-provisioner/nfs-subdir-external-provisioner \
  --namespace nfs-csi --create-namespace \
  --set nfs.server=172.16.0.100 \
  --set nfs.path=/mnt/main_data_storage/k8s-csi \
  --set nfs.mountOptions={nfsvers=4.2} \
  --set storageClass.name=nfs-csi \
  --set storageClass.defaultClass=false
```

Guests need `nfs-common` (baked into CP/worker cloud-init).

Smoke:

```bash
kubectl apply -f - <<'EOF'
apiVersion: v1
kind: PersistentVolumeClaim
metadata: { name: nfs-csi-smoke }
spec:
  accessModes: [ReadWriteMany]
  storageClassName: nfs-csi
  resources: { requests: { storage: 1Gi } }
EOF
kubectl get pvc nfs-csi-smoke   # expect Bound
```

Never reuse API VIP `172.16.30.10` or the PVE guest datastore root for CSI.

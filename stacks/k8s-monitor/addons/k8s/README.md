# Bootstrap: external Prometheus stack → k8s-ha

After Terraform creates CT **231** (`172.16.20.11`), finish monitoring on the guest
and wire scrape credentials into the cluster.

**Grafana** runs on the QDevice Pi (`http://172.16.0.99:3000`), not on this CT.
Canonical ops tree: `papita-proxmox-lab/deploy/setup/misc/monitoring/`
(`papita-sync-k8s-monitor.sh`, `papita-qdevice-grafana.sh`).

Prometheus rule files under `addons/prometheus/rules/` (including `public-edge.yml` for
Envoy Gateway once the public plane is up) are loaded via `prometheus.yml` `rule_files`.

## 1. On the CT — Docker + Compose files

```bash
# as root inside CT 231
apt-get update && apt-get install -y ca-certificates curl
install -m 0755 -d /etc/apt/keyrings
curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] \
  https://download.docker.com/linux/debian $(. /etc/os-release && echo "$VERSION_CODENAME") stable" \
  > /etc/apt/sources.list.d/docker.list
apt-get update && apt-get install -y docker-ce docker-ce-cli containerd.io docker-compose-plugin

mkdir -p /opt/k8s-monitor/secrets
# Prefer: papita-sync-k8s-monitor.sh from papita-proxmox-lab monitoring tree
# Or copy stacks/k8s-monitor/addons/{docker-compose.yml,prometheus,alertmanager} → /opt/k8s-monitor/
```

## 2. In-cluster scrape RBAC

```bash
kubectl apply -f stacks/k8s-monitor/addons/k8s/prometheus-rbac.yaml

kubectl -n monitoring get secret prometheus-external-token -o jsonpath='{.data.token}' \
  | base64 -d > /tmp/k8s-bearer.token

# Install token on the CT (scp / pct push):
#   /opt/k8s-monitor/secrets/k8s-bearer.token   mode 0400
```

## 3. Thin in-cluster exporters (recommended)

Not the full `kube-prometheus-stack` — just targets for the external Prometheus:

```bash
helm repo add prometheus-community https://prometheus-community.github.io/helm-charts
helm repo update

helm upgrade --install node-exporter prometheus-community/prometheus-node-exporter \
  -n monitoring --create-namespace \
  --set-string service.annotations.prometheus\\.io/scrape=true \
  --set-string service.annotations.prometheus\\.io/port=9100

helm upgrade --install kube-state-metrics prometheus-community/kube-state-metrics \
  -n monitoring \
  --set-string service.annotations.prometheus\\.io/scrape=true \
  --set-string service.annotations.prometheus\\.io/port=8080
```

## 4. Start the stack on the CT

```bash
cd /opt/k8s-monitor
docker compose up -d --remove-orphans
docker compose ps
```

| UI | URL |
|----|-----|
| Grafana | http://172.16.0.99:3000 (QDevice Pi — admin password in `/etc/grafana/papita.env` on the Pi) |
| Prometheus | http://172.16.20.11:9090 |
| Alertmanager | http://172.16.20.11:9093 |

Import community dashboards (or use QDevice provisioning under `qdevice-grafana/`) against Prometheus on CT 231.

## Notes

- Prometheus scrapes API VIP `https://172.16.30.10:6443` and kubelet `:10250` on each node InternalIP (`insecure_skip_verify` for lab MVP). It does **not** use apiserver `nodes/proxy`.
- Keep Grafana/Prometheus LAN-only; deny WAN on pfSense for `172.16.20.11` and the Pi UI.
- Alertmanager ships a null receiver stub — wire Slack/email later.

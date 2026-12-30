/**
 * PVE cluster security groups (P1). Creates edge, app, stateful, hatchet, runner,
 * monitor and attaches them to nothing. Guest attachment lives in stacks/edge-gw
 * and stacks/hatchet, gated until a later approved apply.
 * Honour var.manage: fixture/PR plans keep the default false (no API writes);
 * Terraformer apply sets TF_VAR_manage=true and updates the unattached groups.
 * Cluster firewall enable stays in papita-proxmox-lab (R3).
 */

module "cluster_facts" {
  source = "../../../modules/cluster-facts"
}

locals {
  lab        = module.cluster_facts
  manage     = var.manage
  lan        = local.lab.network.lan_cidr
  ts         = local.lab.network.tailscale_cidr
  edge_peers = join(",", [for guest in values(local.lab.compose_edge.guests) : guest.ipv4])
  k8s_nodes = join(",", sort(concat(
    [for node in values(local.lab.k8s.control_planes) : node.ip],
    [for node in values(local.lab.k8s.workers) : node.ip],
  )))
  # Dual-list vnapp (10.20.20.0/24) alongside legacy vmbr0 (172.16.20.0/24) during Phase 3 cutover.
  compose_band = "${cidrhost(local.lan, 20 * 256)}/24,10.20.20.0/24"
  # Tailscale subnet routers for the LAN (main router and backup OpenWrt Pi). They SNAT
  # tailnet traffic to their LAN address. Kept here, not in cluster-facts, because a
  # cluster-facts change selects every live stack for apply.
  tailnet_subnet_routers = join(",", [local.lab.network.lan_gateway, "172.16.0.3"])
  # CT-MON (CT 231) and CT-RUNNER (CT 232 on vnrunner 10.20.10.12).
  ct_mon    = "172.16.20.11"
  ct_runner = "10.20.10.12"
  # Underlay cluster infrastructure (QDevice, PVE nodes, TrueNAS). Non-runner guests
  # must never initiate connections to cluster management or storage underlay IPs.
  infra_underlay = join(",", concat(
    [local.lab.qdevice.host],
    sort([for node in values(local.lab.nodes) : node.ring0_addr]),
    [local.lab.truenas.host],
  ))
  deny_infra_underlay = {
    action  = "DROP"
    type    = "out"
    dest    = local.infra_underlay
    comment = "Block guest egress to PVE hosts, QDevice, and TrueNAS underlay"
  }
  mon_scrape = {
    action  = "ACCEPT"
    type    = "in"
    proto   = "tcp"
    dport   = "9100"
    source  = local.ct_mon
    comment = "node-exporter scrape from CT-MON"
  }
  groups = {
    edge = {
      comment = "Public or tailnet ingress on 443; VRRP between CT-EDGE-A/B"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.lan
          comment = "HTTPS from LAN"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.ts
          comment = "HTTPS from tailnet"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "vrrp"
          source  = local.edge_peers
          comment = "Keepalived VRRP between edge guests"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "udp"
          dport   = "41641"
          source  = local.ts
          comment = "Tailscale direct UDP from tailnet"
        },
        local.mon_scrape,
      ]
    }
    app = {
      comment = "App guest: LAN DNS, CT-PG, CT-HATCHET, registry pulls, runner reconcile SSH, edge-gw ingress"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "22"
          source  = local.ct_runner
          comment = "Compose reconcile SSH from CT-RUNNER"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "3000"
          source  = local.edge_peers
          comment = "Piggies frontend from edge-a/edge-b"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "8000"
          source  = "${local.edge_peers},${local.ct_runner}"
          comment = "SMM API from edge-a/edge-b and CT-RUNNER smoke"
        },
        {
          action  = "ACCEPT"
          type    = "out"
          proto   = "udp"
          dport   = "53"
          dest    = local.lan
          comment = "DNS to LAN"
        },
        {
          action  = "ACCEPT"
          type    = "out"
          proto   = "tcp"
          dport   = "443"
          comment = "Registry and package HTTPS"
        },
        local.mon_scrape,
      ]
    }
    stateful = {
      comment = "CT-PG: Compose band and tailnet admins only"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "5432"
          source  = local.compose_band
          comment = "Postgres from Compose guests (172.16.20.0/24)"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "5432"
          source  = local.tailnet_subnet_routers
          comment = "Postgres from tailnet admins via subnet routers (SNAT)"
        },
      ]
    }
    "piggies-db" = {
      comment = "VM-265 dedicated Piggies prod PostgreSQL: strictly CT-264 (piggies-prod) on 5432"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "5432"
          source  = "172.16.20.64,10.20.20.64"
          comment = "PostgreSQL strictly from CT-264 (piggies-prod, dual-listed for Phase 3)"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "22"
          source  = "${local.ct_runner},${local.tailnet_subnet_routers}"
          comment = "SSH administration from CT-RUNNER and tailnet subnet routers"
        },
        local.mon_scrape,
      ]
    }
    hatchet = {
      comment = "CT-HATCHET: TLS 443 from Hatchet clients and tailnet admins only"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.k8s_nodes
          comment = "Hatchet TLS from K8s nodes (pod egress is node-SNAT)"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.compose_band
          comment = "Hatchet TLS from Compose guests"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.ts
          comment = "Hatchet TLS from tailnet"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.tailnet_subnet_routers
          comment = "Hatchet TLS from tailnet admins via the subnet routers (SNAT)"
        },
        local.mon_scrape,
      ]
    }
    "kev-lab" = {
      comment = "CT-234 (kev-005 GPU API): TCP 8009 from LAN/tailnet, SSH from runner/admins, no infra egress"
      rules = [
        local.deny_infra_underlay,
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "8009"
          source  = local.lan
          comment = "Kev API from LAN"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "8009"
          source  = local.ts
          comment = "Kev API from tailnet"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "22"
          source  = "${local.ct_runner},${local.tailnet_subnet_routers}"
          comment = "SSH administration from CT-RUNNER and tailnet subnet routers"
        },
        local.mon_scrape,
      ]
    }
    runner = {
      comment = "CT-RUNNER: SSH from CI, Terraformer egress to PVE/TrueNAS, block QDevice"
      rules = [
        {
          action  = "DROP"
          type    = "out"
          dest    = local.lab.qdevice.host
          comment = "Block runner egress to Corosync QDevice"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "22"
          source  = local.lan
          comment = "SSH from LAN"
        },
      ]
    }
    monitor = {
      comment = "CT-MON: scrape targets on the LAN"
      rules = [
        {
          action  = "ACCEPT"
          type    = "out"
          proto   = "tcp"
          dest    = local.lan
          comment = "Scrape LAN targets"
        },
      ]
    }
  }
}

module "firewall" {
  source = "../../../modules/pve-firewall"

  manage = local.manage
  groups = local.groups
}

output "planned_groups" {
  value = module.firewall.planned_groups
}

output "manage_pinned" {
  value = local.manage
}

output "ci_mode" {
  value = {
    use_fixture      = var.use_fixture
    use_remote_state = var.use_remote_state
    requested_manage = var.manage
  }
}

/**
 * PVE cluster security groups (P1). Creates edge, app, stateful, runner, monitor
 * and attaches them to nothing. Guest attachment lives in stacks/edge-gw and
 * stacks/hatchet, gated until a later approved apply.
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
  groups = {
    edge = {
      comment = "Public or tailnet ingress on 443; VRRP between CT-EDGE-A/B"
      rules = [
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
      ]
    }
    app = {
      comment = "App guest: LAN DNS, CT-PG, CT-HATCHET, registry pulls"
      rules = [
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
      ]
    }
    stateful = {
      comment = "CT-PG and CT-HATCHET: app guests only"
      rules = [
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "5432"
          source  = local.lan
          comment = "Postgres from LAN; tighten at guest attach"
        },
        {
          action  = "ACCEPT"
          type    = "in"
          proto   = "tcp"
          dport   = "443"
          source  = local.lan
          comment = "Hatchet TLS from LAN; unused on CT-PG"
        },
      ]
    }
    runner = {
      comment = "CT-RUNNER: SSH from CI, registry and package egress"
      rules = [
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

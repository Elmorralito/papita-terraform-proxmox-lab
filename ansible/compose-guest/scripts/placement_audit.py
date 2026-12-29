#!/usr/bin/env python3
"""Read-only Proxmox cluster placement, resource-efficiency, and rebalance audit.

Reads PVE `/api2/json/nodes` and `/api2/json/cluster/resources?type=vm` JSON payloads
(from files or stdin JSON `{"nodes": [...], "guests": [...]}`), evaluates:
  1. Hard anti-affinity pairs (e.g. edge-a != edge-b, smm != piggies-prod)
  2. Role pins (e.g. misc-core-postgres -> pve-001, kev-005 -> pve-005)
  3. Per-node allocated RAM ratio, allocated vCPU overcommit, and live RAM ratio
  4. Cross-node allocation skew across general-purpose nodes (excluding dedicated GPU nodes)
  5. Deterministic best-fit placement recommendations maximizing cluster balance
     while respecting pins, anti-affinity, and power-class node pools.

Never modifies Proxmox state. Never logs credentials.
"""

from __future__ import annotations

import argparse
import json
import sys
from dataclasses import dataclass
from pathlib import Path
from typing import Any

DEFAULT_POLICY: dict[str, Any] = {
    "anti_affinity_pairs": [
        {"name": "edge-ha-peers", "guests": ["edge-a", "edge-b"]},
        {"name": "compose-prod-apps", "guests": ["smm", "piggies-prod"]},
    ],
    "role_pins": {
        "misc-core-postgres": "pve-001",
        "kev-005": "pve-005",
    },
    # Guests that must not be recommended for migration (e.g. retiring K8s VMs on local-lvm).
    "fixed_guests": ["k8s-cp-01", "k8s-worker-01", "k8s-worker-02"],
    # Dedicated nodes excluded from general-purpose rebalance and skew checks.
    "dedicated_nodes": ["pve-005"],
    # Optional power-class node pools for recommendations (core stays on always-on pair).
    "power_pools": {
        "core": ["pve-001", "pve-002"],
        "daytime": ["pve-003", "pve-004", "pve-002"],
    },
    "guest_power_class": {
        "misc-core-postgres": "core",
        "edge-a": "core",
        "edge-b": "core",
        "hatchet": "core",
        "piggies-prod": "core",
        "smm": "daytime",
    },
    "max_live_mem_ratio": 0.75,
    "max_alloc_mem_ratio": 0.85,
    "max_alloc_cpu_ratio": 1.50,
    "max_general_mem_skew": 0.35,
}


@dataclass(frozen=True)
class Guest:
    vmid: int
    name: str
    node: str
    maxmem: int
    maxcpu: int
    mem: int


def _load_guests(raw_guests: list[dict[str, Any]]) -> list[Guest]:
    guests: list[Guest] = []
    for item in raw_guests:
        if item.get("template", 0) == 1:
            continue
        if item.get("status") != "running":
            continue
        name = str(item.get("name") or f"vmid-{item.get('vmid', 'unknown')}")
        node = str(item.get("node") or "")
        if not node:
            continue
        guests.append(
            Guest(
                vmid=int(item.get("vmid", 0)),
                name=name,
                node=node,
                maxmem=int(item.get("maxmem", 0)),
                maxcpu=int(item.get("maxcpu", 0)),
                mem=int(item.get("mem", 0)),
            )
        )
    return guests


def _recommend_moves(
    nodes: dict[str, dict[str, Any]],
    guests: list[Guest],
    policy: dict[str, Any],
) -> list[dict[str, Any]]:
    """Compute a greedy best-fit rebalance plan for unpinned guests."""
    dedicated = set(policy.get("dedicated_nodes", []))
    fixed = set(policy.get("fixed_guests", []))
    pins: dict[str, str] = dict(policy.get("role_pins", {}))
    power_pools: dict[str, list[str]] = policy.get("power_pools", {})
    guest_power: dict[str, str] = policy.get("guest_power_class", {})

    anti_map: dict[str, set[str]] = {}
    for pair in policy.get("anti_affinity_pairs", []):
        g_list = pair.get("guests", [])
        for g in g_list:
            anti_map.setdefault(g, set()).update(x for x in g_list if x != g)

    general_nodes = sorted(n for n in nodes if n not in dedicated)
    if not general_nodes:
        return []

    alloc_mem: dict[str, int] = {n: 0 for n in nodes}
    alloc_cpu: dict[str, int] = {n: 0 for n in nodes}
    placed_on: dict[str, set[str]] = {n: set() for n in nodes}
    target_node: dict[str, str] = {}

    # Seed pinned guests and non-migrated guests on dedicated nodes first.
    movable: list[Guest] = []
    for g in guests:
        if g.name in pins and pins[g.name] in nodes:
            dst = pins[g.name]
            target_node[g.name] = dst
            alloc_mem[dst] += g.maxmem
            alloc_cpu[dst] += g.maxcpu
            placed_on[dst].add(g.name)
        elif g.node in dedicated or g.name in fixed:
            target_node[g.name] = g.node
            alloc_mem[g.node] += g.maxmem
            alloc_cpu[g.node] += g.maxcpu
            placed_on[g.node].add(g.name)
        else:
            movable.append(g)

    # First-Fit Decreasing by (allocated RAM, allocated vCPU, name) for deterministic packing.
    movable.sort(key=lambda g: (-g.maxmem, -g.maxcpu, g.name))

    for g in movable:
        pclass = guest_power.get(g.name)
        candidates = [n for n in power_pools.get(pclass, general_nodes) if n in nodes]
        if not candidates:
            candidates = list(general_nodes)

        conflicts = anti_map.get(g.name, set())
        eligible = [n for n in candidates if not (placed_on[n] & conflicts)]
        if not eligible:
            eligible = [n for n in general_nodes if not (placed_on[n] & conflicts)] or candidates

        max_cpu_r = float(policy.get("max_alloc_cpu_ratio", 1.50))
        max_mem_r = float(policy.get("max_alloc_mem_ratio", 0.85))

        def score(node_name: str) -> tuple[int, float, float, int, str]:
            nd = nodes[node_name]
            mem_r = (alloc_mem[node_name] + g.maxmem) / max(1, int(nd["maxmem"]))
            cpu_r = (alloc_cpu[node_name] + g.maxcpu) / max(1, int(nd["maxcpu"]))
            # Penalize any candidate that would exceed RAM or CPU ceilings first, then minimize RAM skew, then CPU load.
            over_cap = 1 if (mem_r > max_mem_r or cpu_r > max_cpu_r) else 0
            stay_penalty = 0 if node_name == g.node else 1
            return (over_cap, round(mem_r, 4), round(cpu_r, 4), stay_penalty, node_name)

        best = min(eligible, key=score)
        target_node[g.name] = best
        alloc_mem[best] += g.maxmem
        alloc_cpu[best] += g.maxcpu
        placed_on[best].add(g.name)

    moves = []
    for g in sorted(guests, key=lambda x: x.vmid):
        dst = target_node.get(g.name, g.node)
        if dst != g.node:
            moves.append({"vmid": g.vmid, "guest": g.name, "from": g.node, "to": dst})
    return moves


def audit(
    raw_nodes: list[dict[str, Any]],
    raw_guests: list[dict[str, Any]],
    policy: dict[str, Any] | None = None,
) -> dict[str, Any]:
    cfg = {**DEFAULT_POLICY, **(policy or {})}
    nodes: dict[str, dict[str, Any]] = {
        str(n["node"]): n for n in raw_nodes if n.get("status") == "online" and n.get("node")
    }
    guests = _load_guests(raw_guests)
    guest_nodes = {g.name: g.node for g in guests}

    violations: list[str] = []

    for pair in cfg["anti_affinity_pairs"]:
        g_list = pair["guests"]
        if len(g_list) == 2 and g_list[0] in guest_nodes and g_list[1] in guest_nodes:
            if guest_nodes[g_list[0]] == guest_nodes[g_list[1]]:
                violations.append(
                    f"anti-affinity ({pair['name']}): {g_list[0]} and {g_list[1]} both on {guest_nodes[g_list[0]]}"
                )

    for g_name, expected in cfg["role_pins"].items():
        if g_name in guest_nodes and guest_nodes[g_name] != expected:
            violations.append(f"role-pin: {g_name} on {guest_nodes[g_name]}, expected {expected}")

    node_summary: dict[str, dict[str, Any]] = {}
    dedicated = set(cfg["dedicated_nodes"])
    general_alloc_ratios: list[float] = []

    for name in sorted(nodes):
        nd = nodes[name]
        maxmem = max(1, int(nd.get("maxmem", 0)))
        maxcpu = max(1, int(nd.get("maxcpu", 0)))
        live_mem = int(nd.get("mem", 0))
        hosted = [g for g in guests if g.node == name]
        a_mem = sum(g.maxmem for g in hosted)
        a_cpu = sum(g.maxcpu for g in hosted)

        live_r = live_mem / maxmem
        alloc_mem_r = a_mem / maxmem
        alloc_cpu_r = a_cpu / maxcpu

        node_summary[name] = {
            "guests": sorted(g.name for g in hosted),
            "guest_count": len(hosted),
            "live_mem_pct": round(live_r * 100, 1),
            "alloc_mem_pct": round(alloc_mem_r * 100, 1),
            "alloc_cpu_pct": round(alloc_cpu_r * 100, 1),
        }

        if live_r > cfg["max_live_mem_ratio"]:
            violations.append(f"live-mem: {name} at {live_r * 100:.1f}% > {cfg['max_live_mem_ratio'] * 100:.0f}%")
        if alloc_mem_r > cfg["max_alloc_mem_ratio"]:
            violations.append(
                f"alloc-mem: {name} at {alloc_mem_r * 100:.1f}% > {cfg['max_alloc_mem_ratio'] * 100:.0f}%"
            )
        if alloc_cpu_r > cfg["max_alloc_cpu_ratio"]:
            violations.append(
                f"alloc-cpu: {name} at {alloc_cpu_r * 100:.1f}% > {cfg['max_alloc_cpu_ratio'] * 100:.0f}%"
            )
        if name not in dedicated:
            general_alloc_ratios.append(alloc_mem_r)

    skew = (max(general_alloc_ratios) - min(general_alloc_ratios)) if len(general_alloc_ratios) >= 2 else 0.0
    if skew > cfg["max_general_mem_skew"]:
        violations.append(
            f"alloc-mem-skew: general nodes spread is {skew * 100:.1f}pp > {cfg['max_general_mem_skew'] * 100:.0f}pp"
        )

    recommendations = _recommend_moves(nodes, guests, cfg)
    return {
        "nodes": node_summary,
        "general_alloc_mem_skew_pct": round(skew * 100, 1),
        "violations": violations,
        "recommended_moves": recommendations,
        "ok": len(violations) == 0,
    }


def main() -> int:
    parser = argparse.ArgumentParser(description="Audit Proxmox guest placement and resource balance.")
    parser.add_argument("--nodes-file", type=Path, required=True)
    parser.add_argument("--guests-file", type=Path, required=True)
    parser.add_argument("--fail-on-violations", action="store_true")
    args = parser.parse_args()

    nodes_data = json.loads(args.nodes_file.read_text(encoding="utf-8"))
    guests_data = json.loads(args.guests_file.read_text(encoding="utf-8"))
    raw_nodes = nodes_data.get("data", nodes_data) if isinstance(nodes_data, dict) else nodes_data
    raw_guests = guests_data.get("data", guests_data) if isinstance(guests_data, dict) else guests_data

    result = audit(raw_nodes, raw_guests)
    print(json.dumps(result, indent=2, sort_keys=True))
    if args.fail_on_violations and not result["ok"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

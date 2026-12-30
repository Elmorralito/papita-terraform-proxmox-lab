#!/usr/bin/env python3
"""Validate connectors/compose.clients.registry.yaml and collision-check identities.

JSON Schema covers shape. This script unique-checks VMID, IPv4, hostname and
ingress host across reserved inventory and Compose client entries. Reserved
IPv4s are harvested from cluster-facts and stack ipv4_address defaults so the
registry does not copy lab addresses.

Usage:
  compose_registry_check.py [--registry PATH] [--schema PATH]
  compose_registry_check.py --self-test
"""

from __future__ import annotations

import argparse
import ipaddress
import json
import re
import sys
from pathlib import Path
from typing import Any

ROOT = Path(__file__).resolve().parents[2]
DEFAULT_REGISTRY = ROOT / "connectors" / "compose.clients.registry.yaml"
DEFAULT_SCHEMA = ROOT / "connectors" / "compose.schema.json"
STACK_VARS_GLOB = "stacks/*/infra/variables.tf"
LAN_CIDR_RE = re.compile(r'lan_cidr\s*=\s*"([^"]+)"')
EVPN_CIDR = ipaddress.ip_network("10.20.0.0/16")
FORBIDDEN_HOSTS = {"ct-preprod", "piggies-preprod"}
IPV4_RE = re.compile(
    r"\b((?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\.){3}"
    r"(?:25[0-5]|2[0-4][0-9]|1[0-9]{2}|[1-9]?[0-9])\b"
)
DEFAULT_IPV4_RE = re.compile(
    r'variable\s+"ipv4_address"\s*\{.*?default\s*=\s*"([^"]+)"',
    re.S,
)


def _die(errors: list[str]) -> None:
    for err in errors:
        print(f"compose-registry: {err}", file=sys.stderr)
    raise SystemExit(1)


def load_yaml(path: Path) -> Any:
    try:
        import yaml
    except ImportError as exc:
        raise SystemExit("PyYAML required: pip install pyyaml") from exc
    return yaml.safe_load(path.read_text()) or {}


def load_schema(path: Path) -> dict[str, Any]:
    return json.loads(path.read_text())


def validate_schema(doc: Any, schema: dict[str, Any]) -> list[str]:
    try:
        from jsonschema import Draft202012Validator
    except ImportError as exc:
        raise SystemExit("jsonschema required: pip install jsonschema") from exc
    validator = Draft202012Validator(schema)
    errors: list[str] = []
    for err in sorted(validator.iter_errors(doc), key=lambda e: list(e.path)):
        loc = ".".join(str(p) for p in err.path) or "<root>"
        errors.append(f"schema {loc}: {err.message}")
    return errors


def _norm_host(value: str) -> str:
    return value.strip().rstrip(".").lower()


def _strip_cidr(value: str) -> str:
    return value.split("/", 1)[0]


def harvest_lan_cidr(root: Path = ROOT) -> ipaddress.IPv4Network:
    facts = root / "modules" / "cluster-facts" / "main.tf"
    match = LAN_CIDR_RE.search(facts.read_text())
    if not match:
        raise SystemExit("cluster-facts lan_cidr not found")
    return ipaddress.ip_network(match.group(1))


def harvest_reserved_ipv4s(root: Path = ROOT) -> dict[str, str]:
    found: dict[str, str] = {}
    facts = root / "modules" / "cluster-facts" / "main.tf"
    if facts.is_file():
        for match in IPV4_RE.finditer(facts.read_text()):
            found[match.group(0)] = "cluster-facts"
    for path in sorted(root.glob(STACK_VARS_GLOB)):
        text = path.read_text()
        for match in DEFAULT_IPV4_RE.finditer(text):
            found[_strip_cidr(match.group(1))] = str(path.relative_to(root))
    return found


def _claim(
    bucket: dict[Any, str],
    key: Any,
    owner: str,
    kind: str,
    errors: list[str],
) -> None:
    previous = bucket.get(key)
    if previous is not None:
        errors.append(f"duplicate {kind} {key!r}: {previous} and {owner}")
        return
    bucket[key] = owner


def collect_collisions(
    doc: dict[str, Any],
    reserved_ipv4s: dict[str, str] | None = None,
    lan: ipaddress.IPv4Network | None = None,
) -> list[str]:
    errors: list[str] = []
    vmids: dict[int, str] = {}
    ipv4s: dict[str, str] = {}
    hostnames: dict[str, str] = {}
    ingress_hosts: dict[str, str] = {}
    client_envs: dict[tuple[str, str], str] = {}
    secret_prefixes: dict[str, str] = {}

    reserved = doc.get("reserved") or {}
    for guest in reserved.get("guests") or []:
        owner = f"reserved.guest:{guest['id']}"
        _claim(vmids, int(guest["vmid"]), owner, "vmid", errors)
        _claim(hostnames, _norm_host(guest["hostname"]), owner, "hostname", errors)

    harvested = reserved_ipv4s if reserved_ipv4s is not None else harvest_reserved_ipv4s()
    network = lan if lan is not None else harvest_lan_cidr()
    for ipv4, source in harvested.items():
        _claim(ipv4s, ipv4, f"reserved.ipv4:{source}", "ipv4", errors)

    clients = doc.get("clients") or {}
    if not isinstance(clients, dict):
        return errors + ["clients must be a mapping"]

    for key, entry in clients.items():
        owner = f"client:{key}"
        client_id = entry["client_id"]
        env = entry["env"]
        expected_key = f"{client_id}-{env}"
        if key != expected_key:
            errors.append(f"{owner}: map key must be {expected_key!r}")
        _claim(client_envs, (client_id, env), owner, "client_id/env", errors)

        # The app slug may differ from client_id (Piggies lives under /papita/lab/piggies/<env>);
        # it must match the aws-bootstrap ssm-sync principal for that app.
        secrets_prefix = entry["secrets_prefix"]
        if not secrets_prefix.endswith(f"/{env}"):
            errors.append(
                f"{owner}: secrets_prefix must end with '/{env}', got {secrets_prefix!r}"
            )
        _claim(secret_prefixes, secrets_prefix, owner, "secrets_prefix", errors)

        guest = entry["guest"]
        hostname = _norm_host(guest["hostname"])
        if hostname in FORBIDDEN_HOSTS:
            errors.append(f"{owner}: hostname {guest['hostname']!r} is out of scope")
        _claim(vmids, int(guest["vmid"]), owner, "vmid", errors)
        _claim(ipv4s, guest["ipv4"], owner, "ipv4", errors)
        _claim(hostnames, hostname, owner, "hostname", errors)

        addr = ipaddress.ip_address(guest["ipv4"])
        on_sdn = bool(guest.get("bridge")) and addr in EVPN_CIDR
        if addr not in network and not on_sdn:
            errors.append(f"{owner}: ipv4 {guest['ipv4']} is outside {network} or EVPN {EVPN_CIDR}")

        exposures = {item["exposure"] for item in entry["ingress"]}
        if entry["exposure"] not in exposures:
            errors.append(
                f"{owner}: exposure {entry['exposure']!r} is not present in ingress[]"
            )
        if "public" in exposures and entry["exposure"] != "public":
            errors.append(f"{owner}: public ingress requires exposure: public")

        for idx, item in enumerate(entry["ingress"]):
            host = _norm_host(item["host"])
            _claim(ingress_hosts, host, f"{owner}.ingress[{idx}]", "ingress host", errors)

    return errors


def check_registry(
    registry: Path,
    schema_path: Path,
    reserved_ipv4s: dict[str, str] | None = None,
    lan: ipaddress.IPv4Network | None = None,
) -> list[str]:
    doc = load_yaml(registry)
    if not isinstance(doc, dict):
        return ["registry root must be a mapping"]
    errors = validate_schema(doc, load_schema(schema_path))
    if errors:
        return errors
    return collect_collisions(doc, reserved_ipv4s=reserved_ipv4s, lan=lan)


def _client_entry(**overrides: Any) -> dict[str, Any]:
    entry = {
        "client_id": "save-ma-money",
        "env": "prod",
        "repository": "example-org/save-ma-money",
        "target": "compose-pve",
        "manage": False,
        "guest": {
            "kind": "lxc",
            "hostname": "CT-SMM",
            "vmid": 260,
            "ipv4": "192.0.2.40",
            "node": "pve-001",
            "guest_template": "papita-compose-guest-0",
        },
        "exposure": "tailnet",
        "ingress": [
            {
                "service": "web",
                "port": 8080,
                "host": "smm.example.com",
                "exposure": "tailnet",
            }
        ],
        "secrets_prefix": "/papita/lab/save-ma-money/prod",
        "registry_prefix": "ghcr.io/elmorralito/",
        "power": "daytime",
    }
    guest_over = overrides.pop("guest", None)
    entry.update(overrides)
    if guest_over:
        entry["guest"] = {**entry["guest"], **guest_over}
    return entry


def self_test() -> None:
    schema = load_schema(DEFAULT_SCHEMA)
    lan = ipaddress.ip_network("192.0.2.0/24")
    reserved_doc = {
        "apiVersion": "papita.izkolabs/v1",
        "kind": "ComposeClientsRegistry",
        "reserved": {
            "guests": [
                {"id": "misc-core-postgres", "vmid": 230, "hostname": "misc-core-postgres"}
            ]
        },
        "clients": {},
    }
    reserved_ipv4s = {"192.0.2.10": "fixture"}

    def errors_for(doc: dict[str, Any]) -> list[str]:
        schema_errors = validate_schema(doc, schema)
        if schema_errors:
            return schema_errors
        return collect_collisions(doc, reserved_ipv4s=reserved_ipv4s, lan=lan)

    one = dict(reserved_doc)
    one["clients"] = {"save-ma-money-prod": _client_entry()}

    dup_vmid = dict(reserved_doc)
    dup_vmid["clients"] = {
        "save-ma-money-prod": _client_entry(),
        "other-app-prod": _client_entry(
            client_id="other-app",
            repository="example-org/other-app",
            secrets_prefix="/papita/lab/other-app/prod",
            guest={"hostname": "CT-OTHER", "ipv4": "192.0.2.41"},
            ingress=[
                {
                    "service": "web",
                    "port": 8080,
                    "host": "other.example.com",
                    "exposure": "tailnet",
                }
            ],
        ),
    }

    cases: list[tuple[str, dict[str, Any], bool]] = [
        ("empty-ok", reserved_doc, True),
        ("one-entry-ok", one, True),
        (
            "empty-registry-prefix",
            {
                **reserved_doc,
                "clients": {"save-ma-money-prod": _client_entry(registry_prefix="")},
            },
            False,
        ),
        ("dup-vmid", dup_vmid, False),
        (
            "dup-ip-reserved",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(guest={"ipv4": "192.0.2.10"})
                },
            },
            False,
        ),
        (
            "dup-host-reserved",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(
                        guest={"hostname": "misc-core-postgres"}
                    )
                },
            },
            False,
        ),
        (
            "dup-ingress",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(),
                    "other-app-prod": _client_entry(
                        client_id="other-app",
                        repository="example-org/other-app",
                        secrets_prefix="/papita/lab/other-app/prod",
                        guest={
                            "hostname": "CT-OTHER",
                            "vmid": 261,
                            "ipv4": "192.0.2.41",
                        },
                    ),
                },
            },
            False,
        ),
        (
            "preprod-rejected",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-preprod": _client_entry(env="preprod")
                },
            },
            False,
        ),
        (
            "app-slug-prefix-ok",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(
                        secrets_prefix="/papita/lab/smm/prod"
                    )
                },
            },
            True,
        ),
        (
            "prefix-env-mismatch",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(
                        secrets_prefix="/papita/lab/save-ma-money/lab"
                    )
                },
            },
            False,
        ),
        (
            "dup-secrets-prefix",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(),
                    "other-app-prod": _client_entry(
                        client_id="other-app",
                        repository="example-org/other-app",
                        guest={
                            "hostname": "CT-OTHER",
                            "vmid": 261,
                            "ipv4": "192.0.2.41",
                        },
                        ingress=[
                            {
                                "service": "web",
                                "port": 8080,
                                "host": "other.example.com",
                                "exposure": "tailnet",
                            }
                        ],
                    ),
                },
            },
            False,
        ),
        (
            "sizing-ok",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(
                        guest={"cores": 4, "memory_mb": 4096, "disk_gb": 40}
                    )
                },
            },
            True,
        ),
        (
            "sandbox-vmid-rejected",
            {
                **reserved_doc,
                "clients": {
                    "save-ma-money-prod": _client_entry(guest={"vmid": 851})
                },
            },
            False,
        ),
    ]

    failed = 0
    for name, doc, expect_ok in cases:
        errors = errors_for(doc)
        ok = not errors
        if ok != expect_ok:
            failed += 1
            print(f"self-test {name}: expected ok={expect_ok} errors={errors}", file=sys.stderr)
    harvested = harvest_reserved_ipv4s()
    if not harvested:
        failed += 1
        print("self-test harvest: expected reserved IPv4s from hub facts", file=sys.stderr)
    live_errors = check_registry(DEFAULT_REGISTRY, DEFAULT_SCHEMA)
    if live_errors:
        failed += 1
        print(f"self-test live registry: {live_errors}", file=sys.stderr)
    if failed:
        raise SystemExit(f"{failed} self-test case(s) failed")
    print(f"compose-registry: {len(cases)} self-test cases passed")


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--registry", type=Path, default=DEFAULT_REGISTRY)
    parser.add_argument("--schema", type=Path, default=DEFAULT_SCHEMA)
    parser.add_argument("--self-test", action="store_true")
    args = parser.parse_args()
    if args.self_test:
        self_test()
        return
    errors = check_registry(args.registry, args.schema)
    if errors:
        _die(errors)
    print(f"compose-registry: {args.registry.relative_to(ROOT)} ok")


if __name__ == "__main__":
    main()

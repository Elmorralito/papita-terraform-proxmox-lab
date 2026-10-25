#!/usr/bin/env python3
"""Merge desired env into a Proxmox OCI/LXC CT config (POST-create PUT).

Workaround for bpg/terraform-provider-proxmox#2789: OCI create applies image
env only; Terraform environment_variables are ignored until an update. Official
postgres exits immediately without POSTGRES_PASSWORD, so create-with-started
hangs until timeout.

Reads:
  PROXMOX_VE_ENDPOINT   e.g. https://pve:8006/ or https://pve:8006/api2/json
  PROXMOX_VE_API_TOKEN  user@realm!tokenid=secret
  PROXMOX_VE_INSECURE   true|false (default false)
  CT_NODE, CT_VMID
  CT_ENV_JSON           JSON object of env key -> value (desired; wins on merge)

Exits 0 when live conf contains every desired key (values may be redacted in logs).
Never prints secret values.
"""

from __future__ import annotations

import json
import os
import ssl
import sys
import urllib.error
import urllib.parse
import urllib.request
from typing import Any


def _die(msg: str, code: int = 1) -> None:
    print(f"patch_oci_ct_env: {msg}", file=sys.stderr)
    raise SystemExit(code)


def _endpoint_base(raw: str) -> str:
    base = raw.rstrip("/")
    if base.endswith("/api2/json"):
        return base
    return f"{base}/api2/json"


def _request(
    method: str,
    url: str,
    *,
    token: str,
    insecure: bool,
    form: dict[str, str] | None = None,
) -> Any:
    data = None
    headers = {"Authorization": f"PVEAPIToken={token}"}
    if form is not None:
        body = "&".join(
            f"{urllib.parse.quote(k)}={urllib.parse.quote(v)}" for k, v in form.items()
        )
        data = body.encode()
        headers["Content-Type"] = "application/x-www-form-urlencoded"
    ctx = ssl._create_unverified_context() if insecure else None
    req = urllib.request.Request(url, data=data, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, context=ctx, timeout=60) as resp:
            payload = json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        detail = e.read().decode(errors="replace")[:500]
        _die(f"HTTP {e.code} {method} {url}: {detail}")
    except urllib.error.URLError as e:
        _die(f"request failed: {e}")
    if isinstance(payload, dict) and payload.get("errors"):
        _die(f"PVE errors: {payload.get('errors')}")
    return payload.get("data") if isinstance(payload, dict) else payload


def _parse_env(raw: str | None) -> dict[str, str]:
    out: dict[str, str] = {}
    if not raw:
        return out
    for part in raw.split("\0"):
        if not part or "=" not in part:
            continue
        k, v = part.split("=", 1)
        out[k] = v
    return out


def _encode_env(env: dict[str, str]) -> str:
    # Stable order for easier diffs; NUL-separated per PVE API.
    return "\0".join(f"{k}={env[k]}" for k in sorted(env))


def main() -> None:
    endpoint = os.environ.get("PROXMOX_VE_ENDPOINT", "").strip()
    token = os.environ.get("PROXMOX_VE_API_TOKEN", "").strip()
    node = os.environ.get("CT_NODE", "").strip()
    vmid = os.environ.get("CT_VMID", "").strip()
    desired_raw = os.environ.get("CT_ENV_JSON", "").strip()
    insecure = os.environ.get("PROXMOX_VE_INSECURE", "false").lower() in (
        "1",
        "true",
        "yes",
    )

    if not endpoint or not token:
        _die("PROXMOX_VE_ENDPOINT and PROXMOX_VE_API_TOKEN are required")
    if not node or not vmid:
        _die("CT_NODE and CT_VMID are required")
    if not desired_raw:
        _die("CT_ENV_JSON is required")

    try:
        desired = json.loads(desired_raw)
    except json.JSONDecodeError as e:
        _die(f"CT_ENV_JSON is not valid JSON: {e}")
    if not isinstance(desired, dict) or not desired:
        _die("CT_ENV_JSON must be a non-empty object")

    base = _endpoint_base(endpoint)
    conf_url = f"{base}/nodes/{urllib.parse.quote(node)}/lxc/{urllib.parse.quote(vmid)}/config"

    conf = _request("GET", conf_url, token=token, insecure=insecure) or {}
    live = _parse_env(conf.get("env") if isinstance(conf, dict) else None)
    merged = dict(live)
    merged.update({str(k): str(v) for k, v in desired.items()})

    missing_before = sorted(k for k in desired if k not in live)
    print(
        "patch_oci_ct_env: "
        f"node={node} vmid={vmid} live_keys={len(live)} "
        f"desired_keys={len(desired)} missing_before={missing_before}",
        flush=True,
    )

    if missing_before or any(live.get(k) != str(desired[k]) for k in desired):
        _request(
            "PUT",
            conf_url,
            token=token,
            insecure=insecure,
            form={"env": _encode_env(merged)},
        )
        conf2 = _request("GET", conf_url, token=token, insecure=insecure) or {}
        live2 = _parse_env(conf2.get("env") if isinstance(conf2, dict) else None)
        missing_after = sorted(k for k in desired if k not in live2)
        if missing_after:
            _die(f"env PUT did not stick; still missing keys: {missing_after}")
        print(
            f"patch_oci_ct_env: updated env (keys_now={sorted(live2.keys())})",
            flush=True,
        )
    else:
        print("patch_oci_ct_env: desired keys already present; no PUT", flush=True)


if __name__ == "__main__":
    main()

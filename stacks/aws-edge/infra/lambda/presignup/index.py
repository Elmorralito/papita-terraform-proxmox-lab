"""Cognito PreSignUp: deny federated sign-up unless email is allowlisted.

Env ALLOWLIST_EMAILS is a comma-separated list of lowercase emails (from tfvars).
Native AdminCreateUser invites are not blocked (triggerSource AdminCreateUser).
Unknown Google (etc.) federated sign-ups raise — no Envoy OIDC session.
"""

from __future__ import annotations

import os


def _allowlist() -> set[str]:
    raw = os.environ.get("ALLOWLIST_EMAILS", "")
    return {part.strip().lower() for part in raw.split(",") if part.strip()}


def handler(event, context):  # noqa: ANN001, ARG001
    source = event.get("triggerSource", "")
    # AdminCreateUser / AdminConfirm must succeed for option-A/B invites.
    if source.startswith("PreSignUp_AdminCreateUser"):
        return event

    attrs = event.get("request", {}).get("userAttributes", {}) or {}
    email = (attrs.get("email") or "").strip().lower()
    allowed = _allowlist()
    if not email or email not in allowed:
        raise Exception("Sign-up not allowed for this email")

    # Auto-confirm federated users that pass the allowlist (Hosted UI).
    event.setdefault("response", {})
    event["response"]["autoConfirmUser"] = True
    if "email" in attrs:
        event["response"]["autoVerifyEmail"] = True
    return event

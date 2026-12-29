"""GitHub OAuth → OpenID Connect shim for Amazon Cognito.

Cognito talks to this Lambda (HTTP API). GitHub remains OAuth2-only.
Stdlib + boto3 only (JWT signed via KMS RSASSA-PKCS1-v1_5-SHA-256).
"""

from __future__ import annotations

import base64
import hmac
import json
import logging
import os
import urllib.error
import urllib.parse
import urllib.request
from typing import Any

import boto3

logger = logging.getLogger(__name__)

GITHUB_AUTHORIZE = "https://github.com/login/oauth/authorize"
GITHUB_TOKEN = "https://github.com/login/oauth/access_token"
GITHUB_USER = "https://api.github.com/user"
GITHUB_EMAILS = "https://api.github.com/user/emails"

kms = boto3.client("kms")


def _env(name: str) -> str:
    value = os.environ.get(name, "").strip()
    if not value:
        raise RuntimeError(f"missing env {name}")
    return value


def _b64url(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode("ascii")


def _json_response(status: int, body: Any, *, headers: dict[str, str] | None = None) -> dict:
    hdrs = {"content-type": "application/json; charset=utf-8"}
    if headers:
        hdrs.update(headers)
    return {
        "statusCode": status,
        "headers": hdrs,
        "body": json.dumps(body, separators=(",", ":")),
    }


def _redirect(location: str) -> dict:
    return {
        "statusCode": 302,
        "headers": {"location": location},
        "body": "",
    }


def _read_der_len(buf: bytes, i: int) -> tuple[int, int]:
    length = buf[i]
    i += 1
    if length & 0x80:
        n = length & 0x7F
        length = int.from_bytes(buf[i : i + n], "big")
        i += n
    return length, i


def _der_expect(buf: bytes, i: int, tag: int) -> tuple[bytes, int]:
    if i >= len(buf) or buf[i] != tag:
        raise ValueError(f"DER: expected tag {tag:#x} at {i}")
    length, i = _read_der_len(buf, i + 1)
    return buf[i : i + length], i + length


def rsa_spki_to_jwk(der: bytes, kid: str) -> dict[str, str]:
    """Parse SubjectPublicKeyInfo (RSA) DER into a JWK dict."""
    spki, _ = _der_expect(der, 0, 0x30)
    _algo, j = _der_expect(spki, 0, 0x30)
    bitstring, _ = _der_expect(spki, j, 0x03)
    # BIT STRING: first byte is unused-bits count (0 for RSA keys).
    if not bitstring or bitstring[0] != 0:
        raise ValueError("unexpected BIT STRING padding")
    rsa_key, _ = _der_expect(bitstring[1:], 0, 0x30)
    n_bytes, k = _der_expect(rsa_key, 0, 0x02)
    e_bytes, _ = _der_expect(rsa_key, k, 0x02)
    if n_bytes.startswith(b"\x00"):
        n_bytes = n_bytes[1:]
    return {
        "kty": "RSA",
        "use": "sig",
        "alg": "RS256",
        "kid": kid,
        "n": _b64url(n_bytes),
        "e": _b64url(e_bytes),
    }


def _kid() -> str:
    return os.environ.get("KMS_KEY_ID", "github-oidc")[:36]


def _sign_jwt(claims: dict[str, Any]) -> str:
    key_id = _env("KMS_KEY_ID")
    kid = _kid()
    header = {"alg": "RS256", "typ": "JWT", "kid": kid}
    h = _b64url(json.dumps(header, separators=(",", ":")).encode())
    p = _b64url(json.dumps(claims, separators=(",", ":")).encode())
    message = f"{h}.{p}".encode()
    sig = kms.sign(
        KeyId=key_id,
        Message=message,
        MessageType="RAW",
        SigningAlgorithm="RSASSA_PKCS1_V1_5_SHA_256",
    )["Signature"]
    return f"{h}.{p}.{_b64url(sig)}"


def _http_json(url: str, *, data: bytes | None = None, headers: dict[str, str] | None = None) -> Any:
    method = "POST" if data is not None else "GET"
    req = urllib.request.Request(url, data=data, headers=headers or {}, method=method)
    try:
        with urllib.request.urlopen(req, timeout=10) as resp:
            raw = resp.read().decode()
            return json.loads(raw) if raw else {}
    except urllib.error.HTTPError as exc:
        body = exc.read().decode(errors="replace")
        raise RuntimeError(f"HTTP {exc.code} from {url}: {body}") from exc


def _openid_configuration(issuer: str) -> dict:
    return {
        "issuer": issuer,
        "authorization_endpoint": f"{issuer}/authorize",
        "token_endpoint": f"{issuer}/token",
        "userinfo_endpoint": f"{issuer}/userinfo",
        "jwks_uri": f"{issuer}/.well-known/jwks.json",
        "response_types_supported": ["code"],
        "subject_types_supported": ["public"],
        "id_token_signing_alg_values_supported": ["RS256"],
        "scopes_supported": ["openid", "read:user", "user:email"],
        "token_endpoint_auth_methods_supported": ["client_secret_post"],
        "claims_supported": ["sub", "email", "email_verified", "name", "preferred_username", "picture"],
    }


def _jwks() -> dict:
    key_id = _env("KMS_KEY_ID")
    pub = kms.get_public_key(KeyId=key_id)["PublicKey"]
    return {"keys": [rsa_spki_to_jwk(pub, _kid())]}


def _authorize(params: dict[str, str]) -> dict:
    client_id = _env("GITHUB_CLIENT_ID")
    # Cognito passes redirect_uri=https://<domain>/oauth2/idpresponse — forward to GitHub.
    redirect_uri = params.get("redirect_uri", "")
    state = params.get("state", "")
    scope = params.get("scope") or "read:user user:email"
    # Drop openid for GitHub (not a GitHub scope); keep the rest.
    gh_scopes = " ".join(s for s in scope.split() if s != "openid") or "read:user user:email"
    q = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "redirect_uri": redirect_uri,
            "scope": gh_scopes,
            "state": state,
            "allow_signup": "false",
        }
    )
    return _redirect(f"{GITHUB_AUTHORIZE}?{q}")


def _parse_form(body: str, is_b64: bool) -> dict[str, str]:
    if is_b64:
        body = base64.b64decode(body).decode()
    return {k: v[0] for k, v in urllib.parse.parse_qs(body, keep_blank_values=True).items()}


def _primary_email(token: str) -> tuple[str, bool]:
    emails = _http_json(
        GITHUB_EMAILS,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "papita-github-oidc",
        },
    )
    if not isinstance(emails, list):
        return "", False
    primary = next((e for e in emails if e.get("primary")), None)
    chosen = primary or next((e for e in emails if e.get("verified")), None) or (emails[0] if emails else None)
    if not chosen:
        return "", False
    email = str(chosen.get("email") or "")
    verified = bool(chosen.get("verified"))
    # Match Piggies #131: reject GitHub noreply addresses.
    if email.endswith("@users.noreply.github.com"):
        return "", False
    return email, verified


def _token(form: dict[str, str]) -> dict:
    if form.get("grant_type") != "authorization_code":
        return _json_response(400, {"error": "unsupported_grant_type"})
    code = form.get("code", "")
    redirect_uri = form.get("redirect_uri", "")
    expected_client_id = _env("GITHUB_CLIENT_ID")
    expected_client_secret = _env("GITHUB_CLIENT_SECRET")
    client_id = form.get("client_id", "")
    client_secret = form.get("client_secret", "")
    if (
        not client_id
        or not client_secret
        or not hmac.compare_digest(client_id, expected_client_id)
        or not hmac.compare_digest(client_secret, expected_client_secret)
    ):
        return _json_response(401, {"error": "invalid_client"})

    token_body = urllib.parse.urlencode(
        {
            "client_id": client_id,
            "client_secret": client_secret,
            "code": code,
            "redirect_uri": redirect_uri,
        }
    ).encode()
    gh = _http_json(
        GITHUB_TOKEN,
        data=token_body,
        headers={
            "Accept": "application/json",
            "Content-Type": "application/x-www-form-urlencoded",
            "User-Agent": "papita-github-oidc",
        },
    )
    access = gh.get("access_token")
    if not access:
        return _json_response(400, {"error": "invalid_grant", "error_description": gh.get("error")})

    user = _http_json(
        GITHUB_USER,
        headers={
            "Authorization": f"Bearer {access}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "papita-github-oidc",
        },
    )
    email, email_verified = _primary_email(access)
    if not email or not email_verified:
        return _json_response(
            400,
            {
                "error": "invalid_grant",
                "error_description": "no verified non-noreply email on GitHub account",
            },
        )

    issuer = _env("ISSUER").rstrip("/")
    now = int(__import__("time").time())
    sub = str(user["id"])
    claims = {
        "iss": issuer,
        "sub": sub,
        "aud": client_id,
        "iat": now,
        "exp": now + 3600,
        "email": email,
        "email_verified": email_verified,
        "name": user.get("name") or user.get("login") or sub,
        "preferred_username": user.get("login") or sub,
        "picture": user.get("avatar_url") or "",
    }
    id_token = _sign_jwt(claims)
    return _json_response(
        200,
        {
            "access_token": access,
            "token_type": "Bearer",
            "expires_in": 3600,
            "id_token": id_token,
            "scope": gh.get("scope") or "read:user,user:email",
        },
    )


def _userinfo(auth_header: str) -> dict:
    if not auth_header.lower().startswith("bearer "):
        return _json_response(401, {"error": "invalid_token"})
    token = auth_header.split(" ", 1)[1].strip()
    user = _http_json(
        GITHUB_USER,
        headers={
            "Authorization": f"Bearer {token}",
            "Accept": "application/vnd.github+json",
            "User-Agent": "papita-github-oidc",
        },
    )
    email, email_verified = _primary_email(token)
    if not email or not email_verified:
        return _json_response(403, {"error": "invalid_token", "error_description": "no verified usable email"})
    return _json_response(
        200,
        {
            "sub": str(user["id"]),
            "email": email,
            "email_verified": email_verified,
            "name": user.get("name") or user.get("login"),
            "preferred_username": user.get("login"),
            "picture": user.get("avatar_url"),
        },
    )


def handler(event, context):
    try:
        issuer = _env("ISSUER").rstrip("/")
        raw_path = event.get("rawPath") or event.get("path") or "/"
        # HTTP API may prefix stage; normalize.
        path = raw_path if raw_path.startswith("/") else f"/{raw_path}"
        method = (event.get("requestContext") or {}).get("http", {}).get("method") or event.get("httpMethod") or "GET"
        method = method.upper()
        qs = event.get("queryStringParameters") or {}

        if method == "GET" and path in ("/.well-known/openid-configuration", "/.well-known/openid-configuration/"):
            return _json_response(200, _openid_configuration(issuer))
        if method == "GET" and path in ("/.well-known/jwks.json", "/.well-known/jwks.json/"):
            return _json_response(200, _jwks())
        if method == "GET" and path.rstrip("/") == "/authorize":
            return _authorize({k: str(v) for k, v in qs.items()})
        if method == "POST" and path.rstrip("/") == "/token":
            form = _parse_form(event.get("body") or "", bool(event.get("isBase64Encoded")))
            return _token(form)
        if method == "GET" and path.rstrip("/") == "/userinfo":
            headers = {k.lower(): v for k, v in (event.get("headers") or {}).items()}
            return _userinfo(headers.get("authorization", ""))
        return _json_response(404, {"error": "not_found", "path": path})
    except Exception:  # surface generic 500 JSON to Cognito, log details server-side
        logger.exception("github_oidc_handler_failed")
        return _json_response(500, {"error": "server_error", "error_description": "internal error"})

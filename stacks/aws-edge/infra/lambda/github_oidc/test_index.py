"""Unit tests for the GitHub OAuth -> OIDC Lambda shim."""

from __future__ import annotations

import importlib.util
import json
import os
import sys
import types
import unittest
from pathlib import Path
from unittest import mock

_MODULE_PATH = Path(__file__).resolve().with_name("index.py")


def _load_module():
    boto3_stub = types.ModuleType("boto3")

    class _FakeKms:
        def sign(self, **_kwargs):
            return {"Signature": b"fake-rs256-signature"}

    boto3_stub.client = lambda *_args, **_kwargs: _FakeKms()
    with mock.patch.dict(sys.modules, {"boto3": boto3_stub}):
        spec = importlib.util.spec_from_file_location("github_oidc_index", _MODULE_PATH)
        assert spec is not None and spec.loader is not None
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
        return module


class GitHubOidcSecurityTests(unittest.TestCase):
    def setUp(self) -> None:
        self.env_patch = mock.patch.dict(
            os.environ,
            {
                "GITHUB_CLIENT_ID": "cid-123",
                "GITHUB_CLIENT_SECRET": "csec-456",
                "ISSUER": "https://oidc.example.com",
                "KMS_KEY_ID": "kms-key-1",
            },
            clear=False,
        )
        self.env_patch.start()
        self.mod = _load_module()

    def tearDown(self) -> None:
        self.env_patch.stop()

    def test_token_rejects_missing_or_wrong_client_credentials(self) -> None:
        for form in (
            {"grant_type": "authorization_code", "code": "abc"},
            {"grant_type": "authorization_code", "code": "abc", "client_id": "", "client_secret": ""},
            {"grant_type": "authorization_code", "code": "abc", "client_id": "cid-123", "client_secret": ""},
            {"grant_type": "authorization_code", "code": "abc", "client_id": "cid-123", "client_secret": "wrong"},
            {"grant_type": "authorization_code", "code": "abc", "client_id": "wrong", "client_secret": "csec-456"},
        ):
            with self.subTest(form=form):
                resp = self.mod._token(form)
                self.assertEqual(resp["statusCode"], 401)
                self.assertEqual(json.loads(resp["body"])["error"], "invalid_client")

    def test_token_and_userinfo_reject_unverified_email(self) -> None:
        def fake_http(url: str, **_kwargs):
            if "access_token" in url:
                return {"access_token": "gh-tok", "scope": "read:user,user:email"}
            return {"id": 42, "login": "alice", "name": "Alice"}

        with (
            mock.patch.object(self.mod, "_http_json", side_effect=fake_http),
            mock.patch.object(self.mod, "_primary_email", return_value=("alice@example.com", False)),
        ):
            tok_resp = self.mod._token(
                {
                    "grant_type": "authorization_code",
                    "code": "abc",
                    "client_id": "cid-123",
                    "client_secret": "csec-456",
                }
            )
            self.assertEqual(tok_resp["statusCode"], 400)
            self.assertEqual(json.loads(tok_resp["body"])["error"], "invalid_grant")

            ui_resp = self.mod._userinfo("Bearer gh-tok")
            self.assertEqual(ui_resp["statusCode"], 403)
            self.assertEqual(json.loads(ui_resp["body"])["error"], "invalid_token")

    def test_token_and_userinfo_succeed_with_valid_credentials_and_verified_email(self) -> None:
        def fake_http(url: str, **_kwargs):
            if "access_token" in url:
                return {"access_token": "gh-tok", "scope": "read:user,user:email"}
            return {"id": 42, "login": "alice", "name": "Alice", "avatar_url": "https://example.com/a.png"}

        with (
            mock.patch.object(self.mod, "_http_json", side_effect=fake_http),
            mock.patch.object(self.mod, "_primary_email", return_value=("alice@example.com", True)),
        ):
            tok_resp = self.mod._token(
                {
                    "grant_type": "authorization_code",
                    "code": "abc",
                    "client_id": "cid-123",
                    "client_secret": "csec-456",
                }
            )
            self.assertEqual(tok_resp["statusCode"], 200)
            body = json.loads(tok_resp["body"])
            self.assertEqual(body["token_type"], "Bearer")
            self.assertEqual(len(body["id_token"].split(".")), 3)

            ui_resp = self.mod._userinfo("Bearer gh-tok")
            self.assertEqual(ui_resp["statusCode"], 200)
            ui_body = json.loads(ui_resp["body"])
            self.assertEqual(ui_body["email"], "alice@example.com")
            self.assertTrue(ui_body["email_verified"])

    def test_handler_does_not_leak_internal_exception_details(self) -> None:
        with (
            mock.patch.object(self.mod, "_openid_configuration", side_effect=RuntimeError("SECRET_INTERNAL_DETAIL")),
            self.assertLogs(self.mod.logger, level="ERROR"),
        ):
            resp = self.mod.handler({"rawPath": "/.well-known/openid-configuration", "httpMethod": "GET"}, None)
        self.assertEqual(resp["statusCode"], 500)
        self.assertNotIn("SECRET_INTERNAL_DETAIL", resp["body"])
        self.assertEqual(json.loads(resp["body"]), {"error": "server_error", "error_description": "internal error"})


if __name__ == "__main__":
    unittest.main()

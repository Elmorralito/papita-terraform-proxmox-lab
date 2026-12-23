# Cognito federation (Google + GitHub) — opt-in

Aligned with Piggies [platform-identity-cognito](https://github.com/Elmorralito/Piggies-VetPharma-Track/blob/main/docs/platform-identity-cognito.md)
(PR #132): public password + socials move to Cognito Hosted UI; tenant selection stays in the app.

## Hard rules

1. **Do not** set `supported_identity_providers` to include `Google` / `GitHub` until a
   **PreSignUp** (or equivalent allowlist) is live in the **same** change.
2. Without PreSignUp, any Google/GitHub account can mint an Envoy OIDC session on the
   shared pool even with no `app_user`.
3. Invites use a **platform invite principal** (`AdminCreateUser`, …) — not the Piggies
   Deployment role. See Piggies doc §9 Q4.
4. **GitHub** is not a Cognito first-party IdP. This stack deploys a small **OIDC shim**
   (API Gateway HTTP API + Lambda + KMS) and registers it as Cognito IdP `GitHub`
   (`provider_type = OIDC`). App still stores `external_identity.provider = cognito`.

## Current pool (defaults)

- `allow_admin_create_user_only = true`, MFA ON, recovery admin-only.
- Client IdPs: `["COGNITO"]` only until `enable_cognito_federation` is true with
  allowlist + at least one of Google/GitHub secrets.
- IAM user `papita-cognito-invite` (outputs `cognito_invite_user_arn`) for option-A/B invites.

## Enable federation (same apply)

Confirm Lambda (+ KMS + API Gateway) are allowed on this project plan first. Then in
**gitignored** `terraform.tfvars` (or `TF_VAR_*`):

```hcl
enable_cognito_federation = true
cognito_presignup_allowlist_emails = [
  "invited.user@example.com",
]

# Google (optional if GitHub secrets set)
cognito_google_client_id     = "....apps.googleusercontent.com"
cognito_google_client_secret = "...."

# GitHub (optional if Google secrets set)
cognito_github_client_id     = "...."
cognito_github_client_secret = "...."
```

### OAuth app redirect URIs (both providers)

Cognito Hosted UI callback (not the Piggies BFF):

`https://<cognito_domain_prefix>.auth.us-east-2.amazoncognito.com/oauth2/idpresponse`

- **Google Cloud** OAuth client → authorized redirect URI = that URL.
- **GitHub OAuth App** → Authorization callback URL = that **same** Cognito URL
  (the shim forwards Cognito’s `redirect_uri` to GitHub).

Apply via Terraformer. Terraform attaches PreSignUp, creates configured IdPs, and adds
them to the Envoy app client `supported_identity_providers` together.

GitHub path also creates:

- HTTP API + Lambda `papita-edge-cognito-github-oidc`
- KMS RSA key `alias/papita-edge-cognito-github-oidc` (ID-token signing)
- Cognito IdP name `GitHub` pointing at the shim issuer (`cognito_github_oidc_issuer` output)

Update the allowlist (re-apply) when inviting users until the invite outbox syncs it.

## Checklist

- [x] Confirm Lambda / API Gateway / KMS on Free plan (`papita-boundary` includes KMS + Lambda logs)
- [x] Create Google OAuth client (if using Google); redirect = Cognito `/oauth2/idpresponse`
- [x] Create GitHub OAuth App (if using GitHub); callback = Cognito `/oauth2/idpresponse`
- [x] Set tfvars secrets + allowlist; `enable_cognito_federation = true`
- [x] Apply; Hosted UI IdPs = COGNITO + Google + GitHub
- [ ] Piggies: `provider=cognito` schema + exchange path + public cutover (app repo)
- [x] Platform invite keys for `papita-cognito-invite` → Secrets Manager `papita/cognito-invite` (never git)

Until federation is enabled: create Cognito users with `AdminCreateUser` / console
(option A bridge) and matching pre-provisioned app users.

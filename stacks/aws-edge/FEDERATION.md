# Cognito federation (Google / GitHub) — not enabled yet

Aligned with Piggies [platform-identity-cognito](https://github.com/Elmorralito/Piggies-VetPharma-Track/blob/docs/platform-identity-cognito/docs/platform-identity-cognito.md)
(PR #132): public password + socials move to Cognito Hosted UI; tenant selection stays in the app.

## Hard rules

1. **Do not** set `supported_identity_providers` to include `Google` / `GitHub` until a
   **PreSignUp** (or equivalent allowlist) is live in the **same** change.
2. Without PreSignUp, any Google/GitHub account can mint an Envoy OIDC session on the
   shared pool even with no `app_user`.
3. Invites use a **platform invite principal** (`AdminCreateUser`, …) — not the Piggies
   Deployment role. See Piggies doc §9 Q4.

## Current pool

- `allow_admin_create_user_only = true`, MFA ON, recovery admin-only.
- Client IdPs: `["COGNITO"]` only (`cognito.tf`).

## Enablement checklist (future PR)

- [ ] Confirm Lambda (or other PreSignUp compute) is allowed on this project plan
      (`aws freetier get-account-plan-state` + supported-services lists).
- [ ] PreSignUp Lambda: deny unless email ∈ invited/allowlist (synced from app invites).
- [ ] `aws_cognito_identity_provider` Google + GitHub (secrets via tfvars / SSM, never git).
- [ ] Update user pool client `supported_identity_providers` **with** PreSignUp attached.
- [ ] Platform invite IAM + outbox from app user-create.
- [ ] Piggies: `provider=cognito` schema + public cutover (deny parallel password/OAuth).

Until then: create Cognito users with `AdminCreateUser` / console (option A bridge) and
matching pre-provisioned app users.

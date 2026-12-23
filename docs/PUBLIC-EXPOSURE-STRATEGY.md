# Implementation strategy: public HTTPS exposure (option H)

> Status: **implementation in progress** (updated 2026-10-22). Pilot path is live for
> `piggies.agroinversionesrbsas.com`: CloudFront → IPv6 relay → Tailscale → Envoy → Cognito OIDC
> (302 Hosted UI with `X-Origin-Verify`). Code: `stacks/aws-bootstrap`, `stacks/aws-edge`,
> `stacks/k8s-ha/addons/edge/`. This document remains the wave plan; research detail stays in
> [PUBLIC-EXPOSURE.md](./PUBLIC-EXPOSURE.md).
>
> **Still open in-lab:** Cognito Google/GitHub + PreSignUp ([`FEDERATION.md`](../stacks/aws-edge/FEDERATION.md)),
> platform invite principal, Canal before a second public app, Piggies public cutover (app repo).
>
> **Scope (2026-10-19):** the project is the new AWS experience on the Free plan. AWS Shield, IAM Access Analyzer, and Amazon GuardDuty are out of scope until advanced AWS features are activated. Do not add them to the baseline, `aws-bootstrap`, or the edge. Policy checks use the IAM Policy Simulator and CloudTrail.
>
> **Amendment A (2026-10-19)** supersedes conflicting text below (details in PUBLIC-EXPOSURE.md "Amendment A"):
>
> - Project Region is **`us-east-2`**. `us-east-1` is used only for the CloudFront ACM certificate (aliased provider).
> - **No WAF** (not available with CloudFront in this project) and **no flat-rate plan** (Free plan ineligible): CloudFront is pay-as-you-go. Edge controls: geo restriction, Envoy rate limit, Cognito TOTP, origin header secret, relay SG limited to CloudFront ranges.
> - **No OIDC** (`iam:*Provider*` denied): CI uses scoped IAM users in GitHub Environments, rotated every 90 days.
> - **Domain bought externally**; Route 53 only hosts the zone. No Route 53 DNSSEC.
> - **MinIO is decommissioned**, not mirrored; replace the nightly S3→MinIO mirror with an encrypted offsite state backup (the Free plan ends **2027-04-19**).
> - **CNI is Flannel**; Wave 4 includes **Canal** for NetworkPolicy before the second public app.
> - Root has no credentials. **MFA setup is postponed** (not supported on the Free plan): gate G1 and tests T-A/T-B/T-C are deferred until the plan is upgraded; the agent keeps the `aws login` profile in the meantime (read-only use, changes via pull requests). Use a passkey/2-step on the social sign-in provider.

## 1. Goal and definition of done

**Goal:** Piggies-VetPharma-Track reachable at `https://piggies.<domain>.com` by known users
through:

- Route 53
- CloudFront (pay-as-you-go; the flat-rate plan is unavailable on the Free account plan)
- an IPv6-only EC2 relay
- Tailscale
- Envoy Gateway
- a Cognito login with MFA

Cost stays **< $50/yr**, there are **zero inbound ports** at home, and every AWS change goes
through Terraform + Terraformer.

**Done when:**

1. The R §10 verification suite (adapted to H, §8 below) passes, and the Tailscale policy tests
   (R §17.11) are enforced.
2. All AWS resources except the documented manual items (R §19.1) are in Terraform and managed
   by CI with OIDC.
3. Terraform state for every stack is in versioned S3 with locking, with a nightly MinIO mirror.
4. Budget alerts are active, and 30 days of actual spend are within the R §11 estimate.
5. The agent works read-only with MFA-flagged 1 h sessions (R §17.12), verified in CloudTrail.
6. Runbooks exist for incident response, relay rebuild and secret rotation.

## 2. Strategy principles

| #   | Principle                                                | What it means here                                                                                                                                                                |
| --- | -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| P1  | **Pay down security debt first**                         | Fix what is already risky (committed credential, tag-pinned Actions, broad Tailscale grants, insecure cookie) before adding attack surface                                        |
| P2  | **Retire unknowns with cheap spikes before commitments** | MFA-over-`aws login`, IPv6-only relay + DERP, Envoy+Cognito OIDC and CloudFront Free-plan limits are each tested in hours, for cents, before anything is bought or built for real |
| P3  | **Reversible before irreversible**                       | Purchases (domain, RI, flat-rate plan) happen at the last responsible moment. The RI only after weeks of stable on-demand use                                                     |
| P4  | **Private before public**                                | Build and test the public plane over the tailnet first. CloudFront is attached last, and Cognito is in front from the first public request                                        |
| P5  | **Foundations as code early**                            | Identities, state and CI roles come before edge resources, so everything after is reviewed, planned and applied the same way                                                      |
| P6  | **One app, then a template**                             | Piggies is the pilot. Onboarding a second app must be a single PR (R §9 "Onboarding the next app")                                                                                |
| P7  | **Budget visible from day 1**                            | Budget alert is set up in the first hour of the AWS account. Spikes use on-demand IPv6-only resources and are torn down the same day                                              |

## 3. Where to start

Start in two parallel tracks, both with **no AWS spend**:

- **Track 1 (existing repos, security debt + prerequisites):**
  1. **Verify and, if real, rotate/purge the MinIO credential** reported in `envs/lab/backend.tf`
     (R §8, risk R12). It's the most urgent item, independent of this project.
  2. **Confirm the cluster CNI** (`kubectl -n kube-system get ds`) to know whether `NetworkPolicy`
     works (R §2). It decides whether a CNI change joins the plan.
  3. **Piggies app hardening:**
     - set `SESSION_COOKIE_SECURE` / `PUBLIC_APP_ORIGIN` via values
     - disable FastAPI docs outside dev
     - sanitize proxy path segments (R §8, risk R14)

     Useful even on the LAN.

  4. **Repo hardening quick wins:**
     - pin Actions by SHA
     - `permissions: {}` defaults
     - CODEOWNERS
     - artifact `retention-days`
     - Dependabot for stacks/modules

     (R §14)
- **Track 2 (new AWS account foundation):**
  1. R §18 **Phases A–C**: account, root hardening, owner, admin role, baseline, Budget. Skip C4 (Access Analyzer).
  2. R §18 **Phase D**: the three MFA tests (T-A/T-B/T-C). **This is the first decision gate.**

Why here: these items are cheap, unblock everything else, and stay valuable even if the edge design
changes later.

## 4. Roadmap (waves)

Each wave ends with a gate (§6). Effort is a rough estimate for one person working part-time.

| Wave  | Name                                  | Main outcomes                                                                                                                                                                                                                                                                                                                 | Repos                                     | AWS spend                    | Effort (rough) |
| ----- | ------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------- | ---------------------------- | -------------- |
| **0** | Security debt & prerequisites         | Track 1 items; Terraform pinned to ≥ 1.11 in all ~20 places; CI concurrency per stack; tightened Tailscale grants (T2) with policy in git and tests in **report-only** mode                                                                                                                                                   | terraform, proxmox-lab, Piggies           | $0                           | 1–2 weeks      |
| **1** | AWS account foundation                | R §18 A–D done, except Access Analyzer (C4); MFA path **postponed** (gate G1 deferred until the plan is upgraded)                                                                                                                                                                                                             | — (manual)                                | ~$0                          | 1–2 evenings   |
| **2** | Bootstrap IaC, state migration, agent | `stacks/aws-bootstrap` (manual apply); hub + Proxmox stacks state → S3 with `use_lockfile` (done 2026-10-19); MinIO removed, encrypted offsite state backup instead of a mirror; scoped IAM-user CI keys (no OIDC); registry/schema support for AWS stacks; agent enabled read-only (R §18 E–F)                               | terraform                                 | < $1/mo                      | 1–2 weeks      |
| **3** | Edge spikes (throwaway)               | Spike S1: IPv6-only relay + Tailscale + DERP to a test service. Spike S2: Envoy Gateway + Cognito OIDC on the tailnet. Spike S3: CloudFront Free-plan feature check (gate G2)                                                                                                                                                 | scratch branches / console                | cents (on-demand, torn down) | 3–5 evenings   |
| **4** | Cluster public plane (private)        | Domain purchased; Gateway API + Envoy Gateway (ClusterIP); cert-manager + LE wildcard via Route 53; Tailscale operator exposing the Gateway as `tag:k8s-public-gw`; shared OIDC/rate-limit policies; NetworkPolicy enforcement via **Canal** (Flannel + Calico policy; CNI confirmed as Flannel) before the second public app | terraform (addons), proxmox-lab (tailnet) | domain $16 (once)            | 1–2 weeks      |
| **5** | AWS edge via Terraform                | `stacks/aws-edge`: DNS, ACM, Cognito, relay (on-demand), CloudFront pay-as-you-go (no WAF, no plan subscription); "hello" route first, then verification suite (gate G3)                                                                                                                                                      | terraform                                 | ≈ $3/mo on-demand            | 1–2 weeks      |
| **6** | Piggies go-live                       | `HTTPRoute` + `values.public.yaml` via the Helm integrator; soft launch to the owner only, then known users; alerts and runbooks (gate G4)                                                                                                                                                                                    | Piggies, terraform                        | same                         | ~1 week        |
| **7** | Optimize & commit                     | After ≥ 2–4 weeks stable: buy the 1-yr RI; trim agent/CI policies from CloudTrail with the Policy Simulator; weekly drift plan; migrate LAN ingress off ingress-nginx; review DNSSEC / Tier 2 / lab IPv6                                                                                                                      | all                                       | → ≈ $41.70/yr steady state   | ongoing        |

## 5. Critical path and dependencies

```mermaid
flowchart LR
  W0[Wave 0<br/>security debt<br/>TF ≥ 1.11] --> W2
  W1[Wave 1<br/>AWS account<br/>MFA tests] --> G1{G1<br/>MFA path}
  G1 --> W2[Wave 2<br/>bootstrap, S3 state<br/>OIDC, agent]
  W2 --> W3[Wave 3<br/>spikes S1–S3]
  W3 --> G2{G2<br/>edge feasible?}
  G2 -->|yes| W4[Wave 4<br/>domain, cluster<br/>public plane]
  W4 --> W5[Wave 5<br/>aws-edge stack]
  W5 --> G3{G3<br/>verification}
  G3 --> W6[Wave 6<br/>Piggies go-live]
  W6 --> G4{G4<br/>stable 2–4 wks}
  G4 --> W7[Wave 7<br/>RI, optimize]
```

Key dependencies:

| Needs                      | Depends on                                                                 | Reason                                                              |
| -------------------------- | -------------------------------------------------------------------------- | ------------------------------------------------------------------- |
| S3 state migration         | Terraform ≥ 1.11 (Wave 0), `aws-bootstrap` (Wave 2)                        | `use_lockfile`; bucket and roles must exist                         |
| `aws-edge` in Terraformer  | OIDC roles, `papita-lab-aws` Environment, registry/schema changes (Wave 2) | no static keys in CI                                                |
| cert-manager LE certs, ACM | domain + hosted zone (Wave 4)                                              | DNS-01 / DNS validation                                             |
| CloudFront origin          | relay (Wave 5) + public Gateway on the tailnet (Wave 4)                    | origin must answer TLS for `*.domain`                               |
| Go-live                    | Cognito gate + verification suite (Wave 5/G3)                              | never expose without identity in front                              |
| RI purchase                | weeks of stable on-demand (Wave 7/G4)                                      | avoid committing to a wrong size or design                          |
| Agent help in later waves  | Wave 2 agent enablement                                                    | read-only agent can review plans and run diagnostics from Wave 3 on |

Wave 0 and Wave 1 run **in parallel**. Wave 3 spikes S1, S2 and S3 are independent and can run in
any order.

## 6. Decision gates

| Gate                    | When                    | Pass criteria                                                                                                                                                                                                                                                                                                                                                          | If it fails                                                                                                                                                                                                                                      |
| ----------------------- | ----------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **G1: MFA path**        | end of Wave 1           | T-B passes (TOTP to STS works with `aws login` credentials)                                                                                                                                                                                                                                                                                                            | Only T-A passes: keep the `start` command with a local TOTP check. Both fail: CloudShell-started sessions, or the keychain-only owner key restricted to MFA AssumeRole (R §17.12)                                                                |
| **G2: edge feasible**   | end of Wave 3           | **S1:** relay boots IPv6-only, installs packages, joins the tailnet without NAT64, SSM works (or the fallback EC2 Instance Connect Endpoint does); TTFB through DERP to a test page p95 < ~1 s. **S2:** Envoy OIDC with Cognito login + logout works. **S3:** Free plan accepts the custom origin header, wildcard alias (or per-app aliases) and the needed WAF rules | **S1 latency/IPv6 issues:** get lab IPv6 from the ISP, or fall back to option A (needs a public IP, R §6). **S2:** Envoy `ext_authz` + oauth2-proxy. **S3:** CloudFront Function for the header; per-app aliases; adjusted WAF rules (R §16 G11) |
| **G3: ready to expose** | end of Wave 5           | Verification suite (§8) all green; Tailscale tests enforced; Budget alert test received; no CloudFront direct-to-relay bypass                                                                                                                                                                                                                                          | Fix forward; nothing is public until green                                                                                                                                                                                                       |
| **G4: commit**          | 2–4 weeks after go-live | No incidents; spend ≤ estimate; request volume < 50% of the Free plan; relay stable                                                                                                                                                                                                                                                                                    | Stay on-demand; revisit relay size/design before buying the RI                                                                                                                                                                                   |

## 7. Workstreams by repository

| Repository                     | Waves         | Main work items                                                                                                                                                                                                                                      |
| ------------------------------ | ------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `papita-terraform-proxmox-lab` | 0, 2, 4, 5, 7 | CI hardening; TF 1.11 + locking; `stacks/aws-bootstrap`; `stacks/aws-edge`; registry/schema; policy-as-code; state migration; `stacks/k8s-ha/addons/edge/` (Envoy Gateway, cert-manager, Tailscale operator, shared policies, agent RBAC); drift job |
| `papita-proxmox-lab`           | 0, 4          | Tailscale policy file in git + tests (T1/T2, R §17.11); narrow SSH (check mode); fix docs wording ("EFS planned"); replace `pfsense-mcp` admin-key fallback with the read-only OAuth client                                                          |
| `Piggies-VetPharma-Track`      | 0, 6          | Secure cookie / public origin values; FastAPI docs off; proxy path sanitizing; `HTTPRoute` template + `values.public.yaml`; `require_image_digest: true`                                                                                             |
| Manual (owner)                 | 1, 2, 4, 5, 7 | R §18 runbook; domain purchase; flat-rate plan subscription; RI purchase; out-of-band Secrets (R §19.6); Tailscale OAuth/WIF clients                                                                                                                 |

Suggested PR slicing: one concern per PR, so plans and reviews stay small. For example:

- "TF 1.11 pin bump"
- "aws-bootstrap: state bucket"
- "aws-bootstrap: roles"
- "migrate hub state"
- "migrate k8s-ha state"
- "aws-edge: DNS+ACM"
- "aws-edge: Cognito"
- "aws-edge: relay"
- "aws-edge: CloudFront+WAF"

## 8. Verification strategy (option H)

| Layer             | Check                                                                                                                                    | Wave  |
| ----------------- | ---------------------------------------------------------------------------------------------------------------------------------------- | ----- |
| Identity          | Policy Simulator: agent role denies state/secrets/PII/writes (R §18 E3); CloudTrail shows `sourceIdentity=papita-agent` + MFA (R §18 F6) | 2     |
| Tailnet           | Policy `tests` + `sshTests` enforced in CI; the relay can reach only `tag:k8s-public-gw:443`                                             | 0 → 4 |
| Relay             | SG allows only the CloudFront IPv6 origin-facing list; a direct request from elsewhere times out; no SSH port; IMDSv2                    | 5     |
| Origin auth       | Request through **another** CloudFront distribution (or `curl` over the tailnet) without the secret header → 404                         | 5     |
| App gate          | Unauthenticated → Cognito login → MFA → app login; non-allowlisted user denied                                                           | 5–6   |
| Headers / cookies | HSTS (with `includeSubDomains` from the Gateway), `nosniff`, frame protection; `vp_session` has `Secure; HttpOnly; SameSite=Strict`      | 6     |
| Caching           | Two users never see each other's data; only `/_next/static/*` cached                                                                     | 6     |
| App surface       | `/docs`, `/openapi.json`, encoded `..` via the proxy → not reachable                                                                     | 6     |
| DNS               | CAA present; records only from Terraform; registrar lock + auto-renew on                                                                 | 5     |
| Cost              | Budget alert test; Free-plan usage emails at 50/80/100% reach the owner                                                                  | 1, 6  |
| Home exposure     | External scan of the home IP shows **no new open ports**                                                                                 | 6     |

## 9. Budget plan across the rollout

| Period        | Expected AWS spend | Notes                                                                             |
| ------------- | ------------------ | --------------------------------------------------------------------------------- |
| Waves 0–2     | ≈ $0–1/mo          | S3 state cents; no compute                                                        |
| Wave 3 spikes | cents              | IPv6-only on-demand t4g.nano for hours; **no public IPv4** ($0.005/h would apply) |
| Wave 4        | + $16 once         | domain (renewal-priced)                                                           |
| Waves 5–6     | ≈ $3/mo            | on-demand relay ($0.0042/h) + 2 GiB gp3                                           |
| Wave 7 onward | ≈ $41.70/yr        | 1-yr RI ($22.78) + disk ($1.92) + domain ($16) + state (≈ $1), before tax         |

Guardrails:

- Budget alert at **$3/month** from Wave 1.
- Never attach a public IPv4.
- Tear spike resources down the same day.
- Buy the RI only at G4.

## 10. Risks to the plan

| Risk                                                     | Likelihood | Effect                       | Mitigation in the plan                                                                      |
| -------------------------------------------------------- | ---------- | ---------------------------- | ------------------------------------------------------------------------------------------- |
| T-B fails (no MFA-to-STS from `aws login`)               | Medium     | agent/admin CLI flow changes | G1 fallbacks; decided before any bootstrap work                                             |
| DERP latency too high (lab IPv4-only)                    | Medium     | poor user experience         | S1 measures it early; lab IPv6 or option A as fallbacks                                     |
| CloudFront Free-plan limitation (header/wildcard/WAF)    | Medium     | config workarounds           | S3 checks before `aws-edge` is written                                                      |
| Envoy OIDC + Cognito incompatibility                     | Low–Med    | gateway auth redesign        | S2 spike; ext_authz + oauth2-proxy fallback                                                 |
| State migration error                                    | Low        | broken stacks / split brain  | Wave 2 after the TF bump; one stack at a time; `plan` = no changes; MinIO copy kept 30 days |
| Scope creep (Tier 2, EFS, DNSSEC, LAN ingress migration) | High       | delays go-live               | Explicitly parked in Wave 7                                                                 |
| Budget overrun (tax, IPv4 by mistake, plan overage)      | Low–Med    | > $50/yr                     | Budget alert; IPv4 ban in policy-as-code; Free plan can't overage                           |
| Solo-operator bottleneck                                 | High       | slow waves                   | small PRs; read-only agent assists from Wave 2; each wave independently valuable            |

## 11. What not to do early

- Don't **buy the RI** or **subscribe the flat-rate plan** before the design is proven (G2/G3).
- Don't **migrate state** before Terraform ≥ 1.11 and a fresh MinIO backup.
- Don't **expose any hostname** before the Cognito gate and the secret-header check are verified.
- Don't **give the agent access** before the Policy Simulator deny checks pass.
- Don't **attach a public IPv4** to anything, even "temporarily", outside a costed spike.
- Don't **start Tier 2 / EFS / DNSSEC / LAN ingress migration** before go-live.
- Don't **change the OpenWrt router** for this project; option H needs no inbound rules.
- Don't **enable AWS Shield, IAM Access Analyzer, or GuardDuty** until advanced AWS features are activated.

## 12. First two weeks at a glance

| Day(s) | Track 1 (repos)                                                 | Track 2 (AWS)                                                                                       |
| ------ | --------------------------------------------------------------- | --------------------------------------------------------------------------------------------------- |
| 1      | Verify/rotate the MinIO credential; confirm the CNI             | Create account; root hardening; Budget                                                              |
| 2–3    | Piggies cookie/origin/docs hardening PR                         | Owner user, admin role, MFA devices; baseline (CloudTrail, S3 Block Public Access, password policy) |
| 4–5    | Actions SHA pinning + `permissions` + CODEOWNERS PRs            | Workstation setup; MFA tests T-A/B/C → **G1**                                                       |
| 6–8    | Terraform ≥ 1.11 bump PR; CI concurrency per stack              | Draft `stacks/aws-bootstrap` (plan only)                                                            |
| 9–10   | Tailscale policy in git with tests (report-only); narrow grants | Apply `aws-bootstrap`; Policy Simulator checks                                                      |
| 11–14  | State migration, hub first, then each stack                     | Agent enablement (read-only) → start Wave 3 spikes                                                  |

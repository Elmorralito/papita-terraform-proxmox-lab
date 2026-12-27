# Public HTTPS exposure for lab apps (AWS edge)

> Status: **proposal / research only**. Nothing in this doc has been bought, applied, or changed on
> the live cluster or the router. Prices were checked on **2026-10-16** against official vendor
> pages (links inline); check them again before buying.

> ## Amendment A (2026-10-19): Free plan, project Region `us-east-2`
>
> The owner keeps the AWS **Free** account plan (new AWS experience; it expires **2027-04-19**, then
> upgrade within 90 days or the account is deleted). Where the rest of this document disagrees,
> **this block wins**. Verified against the AWS docs and the live account on 2026-10-19:
>
> | Topic      | Earlier text                                                   | Now                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
> | ---------- | -------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
> | Region     | `us-east-1`                                                    | Project Region is **`us-east-2`** (fixed by the contact country; can't change on Free). Only CloudFront, Route 53, the CloudFront ACM certificate and IAM are global or `us-east-1`; everything else (VPC, EC2, SSM, Cognito, S3) is `us-east-2`. The service-control policy denies other services in `us-east-1`                                                                                                                                                                                                                                                                                          |
> | CloudFront | flat-rate **Free plan**                                        | Not available: accounts on the Free account plan are ineligible. Use a standard **pay-as-you-go** distribution (CloudFront's monthly free allowance applies; verify on the pricing page). Route 53 zone is billed ($0.50/month), not bundled                                                                                                                                                                                                                                                                                                                                                               |
> | WAF        | mandatory on the Free plan, 5 rules                            | **Out of scope.** "AWS WAF with CloudFront" is not available in the project Region, and the policy denies `wafv2:AssociateWebACL` in `us-east-1`. Replace with: CloudFront geo restriction, Envoy local rate limit, Cognito TOTP, origin custom-header secret, relay security group limited to CloudFront origin-facing ranges. Edge rate limiting is lost                                                                                                                                                                                                                                                 |
> | Domain     | register in Route 53                                           | Route 53 Domains returns "Free Tier accounts are not supported". Buy the `.com` at an external registrar and delegate NS to a Route 53 hosted zone                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
> | DNSSEC     | Route 53 DNSSEC                                                | Out of scope: KMS key creation is denied in `us-east-1`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |
> | CI auth    | GitHub OIDC roles                                              | `iam:*Provider*` is denied. Use scoped IAM users per function (state, plan, apply) with permission boundaries, stored only in GitHub Environments; rotate every 90 days                                                                                                                                                                                                                                                                                                                                                                                                                                    |
> | Identity   | root MFA, `papita-owner`/`papita-admin` IAM users with console | Root has no credentials here. Human admin = `aws login` (protect the social provider with a passkey/2-step). IAM users can't have console login (`iam:*LoginProfile*` denied). **MFA setup is postponed (owner, 2026-10-19; not supported on the Free plan):** no virtual MFA device, no MFA-gated agent role, tests T-A/T-B/T-C and gate G1 are deferred until the plan is upgraded. Interim: the agent uses the `aws login` profile `Proxmox-AWS-Agent` (administrator session, 12 h, no MFA), so keep it to read-only work and make changes only through pull requests until a scoped agent role exists |
> | CNI        | unconfirmed                                                    | Confirmed **Flannel** (5 `kube-flannel` pods): `NetworkPolicy` is not enforced. Decision: **Canal** (Flannel + Calico policy) before the second public app (R13)                                                                                                                                                                                                                                                                                                                                                                                                                                           |
> | State      | MinIO                                                          | AWS S3 `papita-project-tfstate-946033678981-us-east-2-an`; MinIO is being decommissioned. Add an offsite encrypted state backup because the account is suspended at plan expiry                                                                                                                                                                                                                                                                                                                                                                                                                            |
> | Lab IPv6   | assumed                                                        | The lab has **no IPv6 egress**. Relay is IPv6-only first; the lab path is DERP. Fallback: public IPv4 on the relay (about $3.65/month)                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
>
> Cost in §11/§12 predates this amendment and must be recomputed: the flat-rate plan's bundled zone
> and WAF are gone, the domain price depends on the registrar, and the credits ($120 remaining) cover
> spend only until the plan expires.

The first app to use this is **Piggies-VetPharma-Track** (`Elmorralito/Piggies-VetPharma-Track`,
chart `deploy/helm/piggies-vetpharma`). `example.com` stands in for the real `.com`.

## Briefing

### Purpose

This document researches how to give applications running in the Proxmox homelab Kubernetes
cluster a **public, secure HTTPS URL on a custom `.com` domain**. It must cost **≤ $50 USD/year**,
use **AWS** as the cloud provider, and expose **only explicitly allowed applications** to
**known users**.

It is a **research and decision record**. Nothing described here has been bought, deployed or
changed.

### Context

| Repo                                       | Role in this design                                                                                                                      |
| ------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------- |
| `papita-terraform-proxmox-lab` (this repo) | IaC hub: Terraform stacks, Terraformer CI, Helm integrator, cluster add-ons. Gains two AWS stacks and moves its Terraform state to S3    |
| `papita-proxmox-lab`                       | Maintains the Proxmox cluster, OpenWrt router, Tailscale admin access and lab MCP servers. Gains only tighter Tailscale grants and tests |
| `Piggies-VetPharma-Track`                  | First app to be published (FastAPI + Next.js + Postgres). Needs public-origin and secure-cookie settings and an `HTTPRoute`              |

Starting point: a greenfield AWS account (no cloud architecture yet), an IPv4-only lab behind the
ISP router, a retired ingress-nginx controller, Terraform state in a single on-site MinIO, and
Tailscale already in use for administration.

### The recommendation in one paragraph

Buy the domain at an external registrar and host its DNS in **Route 53** (see Amendment A). Users
reach **CloudFront** (pay-as-you-go, ACM TLS, no WAF). CloudFront forwards to a tiny **IPv6-only EC2 relay**. The relay passes
encrypted traffic through **Tailscale** to a new **Envoy Gateway** in the cluster, which requires
a **Cognito** login with MFA before the app's own login.

The home router opens **no inbound ports**. Only the relay can reach only the public gateway on
port 443. Admin access stays on a separate Tailscale maintenance channel and AWS Session Manager.
Terraform state moves to a versioned **S3** bucket, and all AWS resources are managed by
Terraform through Terraformer with scoped IAM keys held only in GitHub Environments (OIDC is not available on the Free plan). An AI agent gets **read-only**,
**MFA-gated**, **1-hour** AWS sessions under its own role and makes changes only through pull
requests.

### Key numbers

| Item                          | Value                                                                                                                   |
| ----------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| Estimated AWS cost (option H) | **≈ $41.70–47.50 / year** before tax (§11)                                                                              |
| Domain                        | `.com` at an external registrar (price varies; Route 53 Domains is unavailable on Free)                                 |
| Inbound ports opened at home  | **0**                                                                                                                   |
| Long-lived AWS keys           | scoped CI keys in GitHub Environments (state, plan, apply) plus cert-manager's Route 53 key; each rotated every 90 days |
| Agent AWS session             | read-only, MFA (TOTP) per session, 1 h, labelled `papita-agent` in CloudTrail                                           |

### Decisions taken (owner)

- **AWS only.** Tailscale is allowed because it's already in use.
- **Known users only:** Cognito login with MFA in front of every app.
- **Option H**, the hybrid edge: CloudFront → EC2 relay → Tailscale, chosen over the cheaper
  home port-forward (option A).
- **Separate channels:** Tailscale for maintenance, a tag-isolated Tailscale path for service
  traffic. AWS PrivateLink was rejected on cost.
- **Single standalone AWS account:** no Organizations or Identity Center for now; an owner IAM user
  with `aws login` and MFA-gated roles.
- **Agent sessions must carry the MFA flag.**
- **Cost Explorer is not used.**
- **Deferred on the new AWS experience (2026-10-19):** AWS Shield, IAM Access Analyzer, and Amazon GuardDuty are out of scope until advanced AWS features are activated. They are not on the [supported-services list](https://docs.aws.amazon.com/accounts/latest/reference/supported-services-sign-up-new.html). Edge abuse control is WAF rate rules. Policy review is the IAM Policy Simulator plus CloudTrail.
- **Research only:** no implementation in this phase.

### Main trade-offs and risks to keep in mind

- **No DNSSEC within budget** under option H. It's compensated by registrar lock, CAA records, MFA
  and Terraform-managed DNS.
- **Every request goes through Tailscale's shared relay servers (DERP)** until the lab gets IPv6.
  Fine for a low-traffic app; it adds latency.
- **The CloudFront free plan allows 1M requests/month.** A Next.js app needs cache-friendly
  static assets.
- **The retired ingress-nginx stays LAN-only** and should be migrated to Envoy Gateway later.
- **Several items need a quick console or command check before building.** The main ones:
  - whether `aws login` can pass MFA to STS (§17.12)
  - CloudFront Free-plan details
  - Tailscale Personal plan features
  - Session Manager over IPv6

### How to read this document

| If you want…                                      | Read                                                                         |
| ------------------------------------------------- | ---------------------------------------------------------------------------- |
| The decisions and the chosen architecture         | §1, §13 (option H), §11 (cost)                                               |
| The facts and prices behind them                  | §2, §3                                                                       |
| Security risks and mitigations                    | §7–§8 (edge), §12.4 (state), §13.5 (Tailscale), §14 (repo), §17 (identities) |
| Terraform's role and stack layout                 | §19                                                                          |
| Terraform state on S3                             | §12                                                                          |
| Identities, least privilege, AI agent/MCP access  | §17                                                                          |
| What a human must do by hand on a new AWS account | §18                                                                          |
| Gaps found in review and open questions           | §15, §16                                                                     |
| The original port-forward design (fallback)       | §4–§10 (option A)                                                            |
| **How and where to start implementing**           | [PUBLIC-EXPOSURE-STRATEGY.md](./PUBLIC-EXPOSURE-STRATEGY.md)                 |

## 1. Summary

### Decision record (owner, 2026-10-16)

| Question                   | Answer                                   | Effect on design                                                                                                                                                                                              |
| -------------------------- | ---------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Vendor scope               | **AWS only** (reconfirmed)               | Every hosted edge service is AWS; no third-party CDN, DNS or tunnel                                                                                                                                           |
| Audience                   | Known users only                         | Identity check (Cognito + MFA) in front of every public host                                                                                                                                                  |
| Domain                     | `.com`                                   | One Route 53 domain, one first-level subdomain per app                                                                                                                                                        |
| What the home edge exposes | "Only the ports or applications I allow" | Under H: **no inbound ports**; only the relay tag can reach the public Gateway (tcp/443), and an app is public only if it has an `HTTPRoute` on that Gateway. (Under A: one inbound 443 from CloudFront only) |
| CGNAT fallback             | Designer's choice                        | Moot under H (outbound-only from the lab); §6 applies only to fallback A                                                                                                                                      |
| In-cluster gateway         | Cheapest                                 | **Envoy Gateway**: free, and its built-in OIDC means no extra oauth2-proxy pod (§5.1)                                                                                                                         |

### Recommendation

| Piece           | Choice                                                                                                                                                                                         |
| --------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Registrar + DNS | **Route 53**: `.com` at $16/yr; hosted zone attached to the CloudFront Free plan ($0)                                                                                                          |
| Edge            | **CloudFront, flat-rate Free plan**: ACM wildcard cert, mandatory WAF (5 rules). Shield Standard is out of scope (2026-10-19)                                                                  |
| Path to the lab | CloudFront → `origin.example.com` (home public IP, kept current by DDNS) → ISP router DMZ → OpenWrt DNAT `443` (CloudFront origin-facing IPs only) → **new public Gateway VIP** `172.16.30.51` |
| In-cluster edge | **Envoy Gateway (Gateway API)** on its own VIP. The retired ingress-nginx stays LAN-only                                                                                                       |
| Identity check  | **Amazon Cognito** (Essentials, ≤ 10,000 MAU free): admin-created users, TOTP MFA, enforced by the Gateway's OIDC policy                                                                       |
| Origin TLS      | cert-manager + Let's Encrypt wildcard, DNS-01 against Route 53 (free)                                                                                                                          |
| Annual cost     | **$16/yr**, or **$28/yr** with DNSSEC (§4). Under the $50 cap                                                                                                                                  |

**Update (2026-10-16, hybrid-edge requirement):** because a hybrid edge between AWS and the lab is
a goal, **option H is the chosen design** (owner decision, 2026-10-16; §13). An IPv6-only EC2 relay joins the tailnet and
forwards CloudFront traffic to the lab Gateway over Tailscale. The home router opens **no inbound
ports**, and the setup works behind CGNAT. It costs ≈ $41.70–47.50/yr before tax (§11), which means no DNSSEC.

Option A, described in §§3–10, is the cheaper fallback (≈ $17–29/yr) and needs a public IP. Both
options share Route 53, the CloudFront Free plan, Cognito, Envoy Gateway, S3 state (§12) and repo
hardening (§14).

**Preconditions:**

1. The lab must be reachable inbound over **public IPv4**, or over **global IPv6**, since CloudFront
   supports IPv6-only origins. The chain _ISP router → DMZ → OpenWrt_ works only if the ISP router's
   WAN address is public. To check from a lab node:

   ```bash
   curl -s https://checkip.amazonaws.com
   ```

   Compare the result with the ISP router's WAN IP. If they differ, or the WAN IP is in
   `100.64.0.0/10`, the connection is behind CGNAT; go to §6.

2. CloudFront flat-rate plans can't be subscribed from an account on the AWS _Free_ account plan
   ([FRP](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/flat-rate-pricing-plan.html)).
   Use a paid-plan account, which costs nothing by itself. AWS doesn't define the term exactly
   (**UNVERIFIED**).

## 2. Facts this design rests on

### Repo facts (checked in code on 2026-10-16)

- Cluster ingress is **ingress-nginx v1.12.1** (static upstream manifest). MetalLB L2 pool is
  `172.16.30.50–.59`, ingress VIP `.50`. See `stacks/k8s-ha/addons/README.md` and
  `ingress-nginx-metallb.yaml`.
- Workers are `k8s-worker-01` (pve-003, `.31`) and `k8s-worker-02` (pve-001, `.32`), per
  `modules/cluster-facts/main.tf:164-166`.
- The CNI is **not recorded** in the repo. `docs/K8S-HA.md:3` keeps it "out of band", and
  `docs/K8S-BOOTSTRAP.md:132-136` uses Flannel only as an example. **Verify on the cluster**
  (`kubectl -n kube-system get ds`). If it is Flannel alone, `NetworkPolicy` is not enforced.
- Terraform uses only `bpg/proxmox`. State lives in the private S3 bucket
  `papita-project-tfstate-946033678981-us-east-2-an` with `use_lockfile`. CI authenticates with
  GitHub secrets `AWS_TF_STATE_ACCESS_KEY_ID` / `AWS_TF_STATE_SECRET_ACCESS_KEY` for IAM user
  `papita-tf-state` (bucket-only). Do not point those variables at any other AWS API.
- `connectors/iac.schema.json:54` only allows `qemu_guest | lxc_guest | oci_lxc_guest` assets.
- Piggies chart: Ingress host is `piggies.lab.papita` with `tls: []`. The frontend env only sets
  `API_ORIGIN`, `PORT` and `HOSTNAME=0.0.0.0` (`templates/frontend-deployment.yaml:31-37`);
  `ingress.className: nginx` (`values.yaml:47`).
- The app reads `PUBLIC_APP_ORIGIN` (`modules/frontend/src/lib/auth-http.ts:96`) and
  `SESSION_COOKIE_SECURE` (`modules/frontend/src/lib/session.ts:15`). **Neither is set**, so the
  session cookie is sent without `Secure`. The cookie is already `httpOnly` and
  `sameSite: "strict"`, set in `auth-http.ts:70-72,82-84`.
- Only the Next.js frontend needs to be public. It proxies the API server-side
  (`modules/frontend/src/app/api/proxy/[...path]/route.ts`).
- FastAPI is built with default `docs_url`/`openapi_url` (`presentation/api/app.py:86`), so `/docs`
  is live on the backend Service.
- The router is OpenWrt (`openwrt-pi`) in the ISP router's DMZ. Admin access is through Tailscale
  (`papita-proxmox-lab/deploy/docs/`).

### AWS facts

| Item                                         | Value                                                                                                                                                                                                                                       | Source                                                                                                                                                                                                           |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Route 53 `.com` registration **and renewal** | $16.00/yr (was $15 before 2026-07-01); not refundable                                                                                                                                                                                       | [Route 53 domain pricing PDF](https://d32ze2gidvkk54.cloudfront.net/Amazon_Route_53_Domain_Registration_Pricing_20140731.pdf)                                                                                    |
| Route 53 WHOIS privacy / transfer lock       | free / free                                                                                                                                                                                                                                 | [privacy](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/domain-privacy-protection.html), [lock](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/domain-lock.html)                          |
| Hosted zone                                  | $0.50/month; one is auto-created at registration                                                                                                                                                                                            | [pricing](https://aws.amazon.com/route53/pricing/), [register](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/domain-register.html)                                                                   |
| Route 53 DNSSEC signing                      | Route 53 $0; KMS key $1/month = $12/yr                                                                                                                                                                                                      | same; [KMS pricing](https://aws.amazon.com/kms/pricing/)                                                                                                                                                         |
| CloudFront flat-rate **Free** plan           | $0; 1M requests + 100 GB/month; never billed for overage (service may be degraded on sustained excess; WAF/DDoS-blocked requests don't count); 1 distribution + 1 apex per plan; 3 Free plans/account; 5 cache behaviors                    | [pricing](https://aws.amazon.com/cloudfront/pricing/), [FRP](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/flat-rate-pricing-plan.html)                                                     |
| Free plan: WAF                               | mandatory web ACL, 5 rules total (custom + AWS managed); IP rate-based and geo rules included; **no** header/regex matching, CAPTCHA, Bot Control or shared rule groups                                                                     | FRP                                                                                                                                                                                                              |
| Free plan: Route 53                          | covers the attached zone's $0.50/month fee, ≤ 50 records, unlimited alias queries + 1M other queries/month (same account)                                                                                                                   | FRP                                                                                                                                                                                                              |
| Free plan: exclusions                        | **managed** cache, origin-request and response-headers policies only; no access or WAF logs; no origin mTLS (Business+); CloudFront Functions included, Lambda@Edge billed                                                                  | FRP                                                                                                                                                                                                              |
| Host forwarding                              | managed origin request policy `AllViewer` forwards Host; the origin cert must match the origin name or the forwarded Host and chain to a public CA                                                                                          | [docs](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-https-cloudfront-to-custom-origin.html)                                                                                          |
| Custom origins                               | any HTTP(S) server with a **publicly resolvable DNS name**; IPv6-only origins supported since 2025-09                                                                                                                                       | [docs](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/DownloadDistS3AndCustomOrigins.html), [what's new](https://aws.amazon.com/about-aws/whats-new/2025/09/amazon-cloudfront-ipv6-origins/) |
| CloudFront origin IPs                        | `ip-ranges.json`, service `CLOUDFRONT_ORIGIN_FACING` (49 IPv4 / 38 IPv6 prefixes on 2026-10-16); public; SNS change notifications                                                                                                           | [docs](https://docs.aws.amazon.com/vpc/latest/userguide/aws-ip-syntax.html)                                                                                                                                      |
| ACM cert on CloudFront                       | free                                                                                                                                                                                                                                        | [ACM](https://aws.amazon.com/certificate-manager/pricing/). Shield Standard is unsupported on the new AWS experience and is out of scope                                                                         |
| Cognito Lite/Essentials                      | 10,000 MAU/month free, no time limit; TOTP MFA on all tiers; admin-only sign-up via `AllowAdminCreateUserOnly`; OIDC discovery at `cognito-idp.<region>.amazonaws.com/<poolId>/.well-known/openid-configuration`                            | [pricing](https://aws.amazon.com/cognito/pricing/), [plans](https://docs.aws.amazon.com/cognito/latest/developerguide/cognito-sign-in-feature-plans.html)                                                        |
| Route 53 IAM record scoping                  | condition keys `route53:ChangeResourceRecordSetsNormalizedRecordNames` / `…RecordTypes` / `…Actions` (`ForAllValues:StringEquals`)                                                                                                          | [docs](https://docs.aws.amazon.com/Route53/latest/DeveloperGuide/specifying-rrset-conditions.html)                                                                                                               |
| cert-manager Route 53 DNS-01                 | `route53:GetChange` on `change/*`; `ChangeResourceRecordSets` + `ListResourceRecordSets` on the zone, TXT only                                                                                                                              | [cert-manager](https://cert-manager.io/docs/configuration/acme/dns01/route53/)                                                                                                                                   |
| IAM Roles Anywhere                           | no charge; a self-managed CA works as trust anchor                                                                                                                                                                                          | [docs](https://docs.aws.amazon.com/rolesanywhere/latest/userguide/getting-started.html)                                                                                                                          |
| Public IPv4 on AWS                           | $0.005/h = $43.80/yr per address                                                                                                                                                                                                            | [VPC pricing](https://aws.amazon.com/vpc/pricing/)                                                                                                                                                               |
| EC2 t4g.nano                                 | on-demand $36.79/yr; 1-yr Standard RI (no upfront) $22.78/yr; gp3 $0.08/GB-month                                                                                                                                                            | [EC2 pricing](https://aws.amazon.com/ec2/pricing/on-demand/), AWS price list API                                                                                                                                 |
| Lightsail cheapest                           | $3.50/mo IPv6-only; $5/mo with IPv4                                                                                                                                                                                                         | [Lightsail](https://aws.amazon.com/lightsail/pricing/)                                                                                                                                                           |
| Site-to-Site VPN                             | $0.05/h = $438/yr                                                                                                                                                                                                                           | [VPN pricing](https://aws.amazon.com/vpn/pricing/)                                                                                                                                                               |
| API Gateway HTTP API private integration     | needs VPC Link → ALB/NLB/Cloud Map in a VPC                                                                                                                                                                                                 | [docs](https://docs.aws.amazon.com/apigateway/latest/developerguide/http-api-develop-integrations-private.html)                                                                                                  |
| Standalone AWS WAF                           | $5/web ACL + $1/rule per month (≥ $72/yr)                                                                                                                                                                                                   | [WAF pricing](https://aws.amazon.com/waf/pricing/)                                                                                                                                                               |
| Terraform domain resources                   | `aws_route53domains_domain` registers (purchases); `aws_route53domains_registered_domain` adopts an existing domain; the API is in `us-east-1` only; **unavailable on the Free plan** ("Free Tier accounts are not supported", Amendment A) | provider docs, [endpoints](https://docs.aws.amazon.com/general/latest/gr/r53.html)                                                                                                                               |

### Cluster-side facts

| Item                               | Value                                                                                                                                                                                                                                                                                                                                                                                                                                                                    | Source                                                                                                                                                                                                                                                                                                                                                                     |
| ---------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| ingress-nginx                      | **retired**; maintenance ended March 2026, no further security fixes                                                                                                                                                                                                                                                                                                                                                                                                     | [k8s blog](https://kubernetes.io/blog/2025/11/11/ingress-nginx-retirement/)                                                                                                                                                                                                                                                                                                |
| CVE-2025-1974 (IngressNightmare)   | CVSS 9.8 admission-webhook RCE; fixed in v1.12.1 / v1.11.5                                                                                                                                                                                                                                                                                                                                                                                                               | [k8s blog](https://kubernetes.io/blog/2025/03/24/ingress-nginx-cve-2025-1974/)                                                                                                                                                                                                                                                                                             |
| Let's Encrypt limits               | 50 certs per registered domain per week                                                                                                                                                                                                                                                                                                                                                                                                                                  | [LE](https://letsencrypt.org/docs/rate-limits/)                                                                                                                                                                                                                                                                                                                            |
| Envoy Gateway                      | latest stable v1.9.2. `SecurityPolicy.oidc` (issuer, `clientID`, `clientSecret` Secret ref, `redirectURL`, `logoutPath`, cookie settings) can target an `HTTPRoute` or a `Gateway`. `EnvoyProxy` `envoyService.annotations` allows MetalLB IP pinning. `BackendTrafficPolicy` local rate limit needs no Redis but applies per replica                                                                                                                                    | [releases](https://gateway.envoyproxy.io/news/releases/), [OIDC](https://gateway.envoyproxy.io/docs/tasks/security/oidc/), [EnvoyProxy](https://gateway.envoyproxy.io/docs/tasks/operations/customize-envoyproxy/), [rate limit](https://gateway.envoyproxy.io/docs/tasks/traffic/local-rate-limit/)                                                                       |
| Envoy Gateway footprint (defaults) | controller 100m CPU / 256Mi; Envoy proxy 100m / 512Mi, plus a 10m / 32Mi sidecar, per replica                                                                                                                                                                                                                                                                                                                                                                            | [values](https://github.com/envoyproxy/gateway/blob/v1.9.2/charts/gateway-helm/values.tmpl.yaml), [shared_types.go](https://github.com/envoyproxy/gateway/blob/v1.9.2/api/v1alpha1/shared_types.go)                                                                                                                                                                        |
| Gateway API                        | v1.6.3; `HTTPRoute` header match `Exact` is **Core**                                                                                                                                                                                                                                                                                                                                                                                                                     | [httproute_types.go](https://github.com/kubernetes-sigs/gateway-api/blob/v1.6.3/apis/v1/httproute_types.go)                                                                                                                                                                                                                                                                |
| CloudFront managed policies        | `CachingDisabled` `4135ea2d-6df8-44a3-9df3-4b5a84be39ad`; `CachingOptimized` `658327ea-f89d-4fab-a63d-7e88639e58f6`; `AllViewer` `216adef6-5c7f-47e4-b989-5492eafa07d3`; `SecurityHeadersPolicy` `67f7725c-6f97-4210-82d7-5512b31e9d03`, which sets HSTS `max-age=31536000` (no `includeSubDomains`), `nosniff` (overrides the origin), `X-Frame-Options: SAMEORIGIN` and `Referrer-Policy: strict-origin-when-cross-origin`; the origin's own values win for the others | [cache](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-cache-policies.html), [origin request](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-origin-request-policies.html), [headers](https://docs.aws.amazon.com/AmazonCloudFront/latest/DeveloperGuide/using-managed-response-headers-policies.html) |

## 3. AWS options evaluated

Each annual cost includes the $16 `.com`.

| #           | Architecture                                                                                           | $/yr                    | Inbound at home                | Home IP published        | Security                                                                | Ops burden                                  | Verdict                               |
| ----------- | ------------------------------------------------------------------------------------------------------ | ----------------------- | ------------------------------ | ------------------------ | ----------------------------------------------------------------------- | ------------------------------------------- | ------------------------------------- |
| **A**       | **Route 53 + CloudFront Free plan → home origin (DDNS) → OpenWrt allowlist → Envoy Gateway + Cognito** | **16** (28 with DNSSEC) | 443, CloudFront IPs only       | via the `origin.` record | Good: WAF + Cognito MFA + 3-layer origin lockdown (Shield out of scope) | Medium                                      | Fallback (cheaper; needs a public IP) |
| A6          | Same as A, with an IPv6 origin (`AAAA`) for CGNAT lines with home IPv6                                 | 16 (28)                 | 443/IPv6, CloudFront IPv6 only | IPv6 prefix              | Same as A                                                               | Medium (+ IPv6→IPv4 passthrough on OpenWrt) | CGNAT fallback #1 (§6)                |
| **H** (= D) | **CloudFront → IPv6-only EC2 t4g.nano relay → Tailscale → lab Gateway**                                | ≈ 41.7–47.5 (§11)       | none                           | no                       | Strong; the relay is a second exposed host (SG: CloudFront only)        | Medium-high                                 | **Chosen** (§13)                      |
| B           | Route 53 → API Gateway HTTP API → home public URL                                                      | 22 + $1/M req           | 443                            | yes                      | Weaker than A (no WAF on HTTP API, 30 s timeout)                        | Medium                                      | Rejected: CloudFront does more for $0 |
| C           | AWS edge → VPC Link → NLB → Site-to-Site VPN → lab                                                     | 450+                    | none                           | no                       | Strong                                                                  | High                                        | Rejected: about 10× budget            |
| E           | Route 53 straight to the home IP, no CDN                                                               | 22                      | 443 open to the world          | yes                      | Weak: no WAF/DDoS, origin fully public                                  | Low                                         | Rejected                              |
| L           | Lightsail relay (IPv6-only / with IPv4)                                                                | 58 / 76                 | none                           | no                       | Strong                                                                  | High                                        | Rejected: over budget                 |

## 4. Cost breakdown (option A)

| Line item                                           | Monthly | Annual     | Notes                                                                                               |
| --------------------------------------------------- | ------- | ---------- | --------------------------------------------------------------------------------------------------- |
| `.com` via Route 53 (renewal price)                 | —       | **$16.00** | taxes extra                                                                                         |
| Route 53 hosted zone + queries                      | $0      | $0         | covered once the zone is attached to the CloudFront Free plan (≤ 50 records); $6/yr if not attached |
| CloudFront Free plan (WAF, ACM)                     | $0      | $0         | Shield Standard is out of scope                                                                     |
| Cognito Essentials (≤ 10,000 MAU)                   | $0      | $0         |                                                                                                     |
| AWS Budgets notifications, CloudTrail event history | $0      | $0         | an S3 trail adds only a few cents of storage                                                        |
| **Baseline total**                                  |         | **$16.00** |                                                                                                     |
| DNSSEC KMS key (recommended)                        | $1.00   | $12.00     | confirm DNSSEC is allowed on a plan-attached zone                                                   |
| **Total with DNSSEC**                               |         | **$28.00** | $22 headroom; worst case (zone not attached) $34                                                    |

Budget guard: an AWS Budget alerting at **$3/month** on actual and forecast spend (R9).

## 5. Architecture (option A)

```mermaid
flowchart LR
  U[Known user browser] -->|HTTPS piggies.example.com| R53[Route 53<br/>ALIAS → CloudFront]
  R53 --> CF[CloudFront Free plan<br/>ACM *.example.com · WAF<br/>managed security headers · CachingDisabled]
  CF -->|HTTPS + X-Origin-Verify secret<br/>Host: piggies.example.com| ORI[origin.example.com<br/>A = home public IP · DDNS]
  ORI --> ISP[ISP router<br/>DMZ → OpenWrt]
  ISP --> OWRT[OpenWrt<br/>DNAT 443 → 172.16.30.51<br/>src ∈ CLOUDFRONT_ORIGIN_FACING]
  OWRT --> GW[Envoy Gateway 'public'<br/>MetalLB VIP 172.16.30.51<br/>LE cert · header match · OIDC]
  GW -->|OIDC| COG[Amazon Cognito<br/>admin-created users · TOTP MFA]
  GW --> FE[piggies frontend :3000]
  FE --> API[piggies api :8000<br/>ClusterIP only]
  API --> PG[(misc-core Postgres<br/>172.16.20.10)]
  LAN[LAN / Tailscale admins] --> NGX[ingress-nginx .50<br/>LAN only, never forwarded]
```

Key properties:

1. **Exposure is an explicit allowlist at every layer.**
   - Router: one DNAT rule, port 443 only, source restricted to CloudFront.
   - Gateway: only hostnames with an `HTTPRoute` attached to `public` exist; anything else gets 404.
   - Everything else stays unreachable from the internet: ingress-nginx `.50`, the k8s API, Proxmox,
     MinIO, Grafana, TrueNAS and SSH.
2. **Two ingress planes.** Public traffic lands only on the new Gateway at `172.16.30.51`. The
   retired ingress-nginx VIP `.50` is never port-forwarded.
3. **CloudFront is the only client the origin accepts.** It must pass three checks, and failing any
   one means the request is dropped or gets a 404:
   - the OpenWrt source-IP allowlist
   - the secret `X-Origin-Verify` header, matched in the `HTTPRoute`
   - valid TLS for an allowed SNI
4. **Nobody reaches the app unauthenticated.** First a Cognito login with MFA at the Gateway, then
   the app's own JWT login.
5. **One distribution serves many apps.** Alternate name `*.example.com` with an ACM wildcard cert.
   The managed `AllViewer` policy forwards Host, and the Gateway routes by hostname. The origin cert
   is a Let's Encrypt wildcard `*.example.com`, so CloudFront's origin TLS check passes for every
   app host. If the Free plan rejects wildcard alternate names, list one alternate name per app.
6. **Free-plan limits shape the config:**
   - Managed policies only: `CachingDisabled` as the default, `CachingOptimized` for
     `/_next/static/*`, `AllViewer`, and the managed security-headers policy. CSP and other custom
     headers are set at the Gateway.
   - No CloudFront access or WAF logs, so the Gateway is the system of record.
   - WAF can't match headers, so the secret-header check lives in the Gateway.

### 5.1 Gateway choice ("cheapest")

Both candidates are free and open source. The cost difference is the number of components to run
and patch.

|                      | Envoy Gateway                                                                                                | Traefik OSS                                            | Keep ingress-nginx          |
| -------------------- | ------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------ | --------------------------- |
| License cost         | $0                                                                                                           | $0                                                     | $0                          |
| Pods for this design | controller + Envoy proxy                                                                                     | Traefik + **oauth2-proxy** (OIDC isn't in Traefik OSS) | —                           |
| OIDC → Cognito       | built into `SecurityPolicy` (generic OIDC; Cognito isn't named in the docs, but a maintainer demo uses it)   | via ForwardAuth + oauth2-proxy                         | —                           |
| Requests (defaults)  | ≈ 0.3 CPU / 1.3 GiB with 2 proxy replicas; lower `EnvoyProxy` resources to about 50m / 128Mi for lab traffic | Traefik + oauth2-proxy, similar or smaller             | —                           |
| Secret-header check  | Gateway API `HTTPRoute` header match (Core)                                                                  | same                                                   | —                           |
| Maintained           | yes                                                                                                          | yes                                                    | **no (retired March 2026)** |
| Verdict              | **Chosen**: fewest parts, native Gateway API                                                                 | viable                                                 | rejected for public traffic |

Envoy Gateway also becomes the migration target for the LAN ingress later, so it is one controller
instead of two.

## 6. If the lab is behind CGNAT

> Option H (§13) avoids this question entirely. The options below apply only to option A.

Options in order of preference, all AWS-scoped:

1. **Ask the ISP for a public IPv4.** Often free or a small fee. Back to option A at $16/yr.
2. **Use home global IPv6 (option A6).** Many ISPs give native IPv6 even behind IPv4 CGNAT.
   - `origin.example.com` becomes an `AAAA` record (DDNS updates it). Cost stays at **$16/yr**.
   - The cluster VIP is IPv4, so OpenWrt needs a TCP passthrough on `[wan6]:443` →
     `172.16.30.51:443` (for example HAProxy in TCP mode), restricted to the 38 IPv6
     `CLOUDFRONT_ORIGIN_FACING` prefixes.
   - Check with `ip -6 addr show scope global` on OpenWrt.
3. **IPv6-only EC2 t4g.nano relay (option D).**
   - A reverse proxy on the relay is a CloudFront IPv6 origin, and the relay has no public IPv4
     charge.
   - Cost: 1-yr Standard RI $22.78 + 8 GiB gp3 $7.68 + domain $16 ≈ **$46.50/yr**. That fits with
     $3.50 headroom and no DNSSEC. On-demand is about $60.50/yr.
   - Transport back to the lab: the relay has only IPv6. If the lab also has no IPv6, it can only
     reach the relay through the existing **Tailscale** tailnet, which already exists for admin
     access, using Tailscale's relay servers. Otherwise a dual-stack relay is needed, and its public
     IPv4 ($43.80/yr) breaks the budget.
   - Hardening: automatic security updates, SSM-only access (no SSH), and a security group allowing
     443 only from CloudFront's IPv6 origin-facing prefix list.

## 7. Threat model

**Assets:**

- patient and inventory data in Postgres
- user sessions
- the AWS account and the domain
- the home LAN: Proxmox, MinIO state, TrueNAS, the k8s API
- the cluster itself

**Adversaries:**

- internet scanners and bots
- credential stuffers
- targeted attackers who learn the home IP
- a malicious or compromised app user
- a leaked CI or cluster credential
- supply-chain tampering

**Trust boundaries:**

- Internet ↔ CloudFront
- CloudFront ↔ home WAN
- OpenWrt ↔ k8s VIP
- Gateway ↔ app pods
- app pods ↔ LAN (misc-core Postgres and everything else on `172.16.0.0/16`)
- GitHub runner ↔ AWS

## 8. Security risks and mitigations

Severity is likelihood × impact for this setup, before mitigation.

| ID  | Risk                                                                                                                                                                          | Sev                        | Mitigation                                                                                                                                                                                                                                                                                                                                                  | Where                        |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ---------------------------- |
| R1  | **Origin bypass**: an attacker hits the home IP directly, skipping WAF/Cognito                                                                                                | High                       | OpenWrt DNAT only from AWS `CLOUDFRONT_ORIGIN_FACING` ranges (ipset refreshed daily from `ip-ranges.json`); `HTTPRoute` requires `X-Origin-Verify: <secret>` (no match → 404); the Gateway listener only accepts `*.example.com` SNI                                                                                                                        | OpenWrt, Gateway, CloudFront |
| R2  | **Unintended exposure**: another LAN service becomes reachable                                                                                                                | High                       | OpenWrt WAN zone `input=REJECT`, `forward=REJECT`; exactly one DNAT rule, to `.51` only; public `HTTPRoute`s only through reviewed PRs; policy check rejecting routes on the `public` Gateway without the header match + OIDC policy; external scan after every router change                                                                               | OpenWrt, `policy/iac`        |
| R3  | **Retired ingress-nginx exposed to the internet**: no more CVE fixes; history of critical RCE (CVE-2025-1974)                                                                 | High                       | Never forward to `.50`; the public plane is the maintained Envoy Gateway; migrate LAN ingresses next; keep the ingress-nginx admission webhook cluster-internal                                                                                                                                                                                             | k8s addons                   |
| R4  | **Unauthenticated access or credential stuffing**                                                                                                                             | High                       | Cognito check (`AllowAdminCreateUserOnly`, TOTP MFA required, strong password policy) before any app page; WAF IP rate-based rules on login/callback paths; AWS managed IP-reputation rule (counts toward the 5); optional geo rule for expected countries                                                                                                  | Cognito, CloudFront WAF      |
| R5  | **Session cookie over HTTP or theft**                                                                                                                                         | Med                        | `SESSION_COOKIE_SECURE=true`; viewer protocol `redirect-to-https`, TLS policy `TLSv1.2_2021`; HSTS: the Gateway sends `max-age=31536000; includeSubDomains` (the managed CloudFront policy lacks `includeSubDomains` and doesn't override the origin's value); cookie already `httpOnly` + `SameSite=Strict`                                                | chart values, CloudFront     |
| R6  | **CDN caches authenticated responses** (data leaks between users) or **cache poisoning**                                                                                      | High                       | Default behavior `CachingDisabled`; cache only `/_next/static/*`; never cache `/api/*`                                                                                                                                                                                                                                                                      | CloudFront                   |
| R7  | **Host-header injection or open redirect**                                                                                                                                    | Med                        | `PUBLIC_APP_ORIGIN=https://piggies.example.com` (the app avoids reflecting Host when set); explicit Gateway listener/route hostnames                                                                                                                                                                                                                        | chart values, Gateway        |
| R8  | **Domain or DNS hijack**                                                                                                                                                      | High                       | Root MFA; transfer lock + auto-renew; DNSSEC (+$12/yr); CAA allowing only `amazon.com` and `letsencrypt.org`; all records in Terraform; CloudTrail on Route 53 changes                                                                                                                                                                                      | Route 53, Terraform          |
| R9  | **AWS account takeover or bill shock**                                                                                                                                        | High                       | Root: hardware/TOTP MFA, no access keys; daily use through MFA-gated IAM roles (§17.3); Budget alert at $3/month; CloudTrail; the flat-rate plan can't overage                                                                                                                                                                                              | AWS account                  |
| R10 | **Leaked in-cluster AWS credentials** (cert-manager DNS-01, DDNS updater)                                                                                                     | Med                        | Two separate IAM principals scoped with Route 53 condition keys: cert-manager can only touch TXT `_acme-challenge.example.com`; DDNS can only touch A/AAAA `origin.example.com`. Keys live in k8s Secrets created out-of-band (never in git), rotated ≤ 90 days. Upgrade path: IAM Roles Anywhere (free, self-managed CA) to drop static keys               | IAM, k8s                     |
| R11 | **CI credential misuse**: a new AWS provider in the same job as the MinIO `AWS_*` env vars; the self-hosted runner gains AWS power                                            | High                       | GitHub OIDC → IAM role (no static AWS keys); trust policy pinned to `repo:Elmorralito/papita-terraform-proxmox-lab` + the apply environment; MinIO creds passed via `-backend-config`/a named profile; role scoped to Route 53, CloudFront, ACM, WAF, Cognito and the two IAM users only                                                                    | `reusable-iac.yml`, IAM      |
| R12 | **Existing committed MinIO root credential** reported in an `envs/lab/backend.tf` comment (value not repeated here)                                                           | High                       | Rotate the MinIO root password; replace it with a placeholder; purge from git history                                                                                                                                                                                                                                                                       | terraform repo               |
| R13 | **Lateral movement** from a compromised app pod into the LAN (Proxmox, MinIO, TrueNAS)                                                                                        | High                       | If the CNI is Flannel alone (unconfirmed, §2), `NetworkPolicy` is ignored, so add enforcement (Calico policy-only / Canal, or Cilium), then default-deny egress except DNS, the API Service and `172.16.20.10:5432`. On misc-core, allow 5432 only from worker IPs; least-privilege DB user; Pod Security `restricted`; non-root, read-only root filesystem | k8s, misc-core               |
| R14 | **Frontend proxy path traversal**: `/api/proxy/[...path]` joins raw segments, so an encoded `..` may reach non-`/api/v1` backend routes such as `/docs` with the user's token | Low–Med (**needs a test**) | Reject `.`/`..`/encoded-slash segments; disable FastAPI `docs_url`/`openapi_url`/`redoc_url` outside dev                                                                                                                                                                                                                                                    | Piggies app                  |
| R15 | **MITM or downgrade between CloudFront and home**                                                                                                                             | Med                        | Origin protocol `https-only`, minimum TLSv1.2, valid LE cert matching the forwarded Host. CloudFront→origin mTLS exists (since January 2026, no charge) but only on Business/Premium, hence the IP allowlist + secret header                                                                                                                                | CloudFront, Gateway          |
| R16 | **DoS or uplink saturation**                                                                                                                                                  | Med                        | WAF rate rules at the edge (Shield Standard is out of scope); origin unreachable except from CloudFront; the Free plan degrades instead of billing; Envoy local rate limit at the Gateway                                                                                                                                                                   | CloudFront, Gateway          |
| R17 | **Supply-chain tampering** of images (app, Envoy Gateway, cert-manager)                                                                                                       | Med                        | Pin by digest; `gates.require_image_digest: true`; Trivy already in CI                                                                                                                                                                                                                                                                                      | charts, addons               |
| R18 | **Secret header leak** (part of R1)                                                                                                                                           | Low                        | Stored only in Terraform (a sensitive var from a GitHub Environment secret) and a k8s Secret; rotate quarterly, accepting two values during rollover; never the only control                                                                                                                                                                                | Terraform, Gateway           |
| R19 | **Detection gap**                                                                                                                                                             | Med                        | Envoy access logs + 401/403/429/5xx alerts in the existing Prometheus/Alertmanager (`stacks/k8s-monitor`); WAF sampled requests in the console (CloudFront logs aren't on the Free plan); Cognito sign-in failure metrics; CloudTrail                                                                                                                       | k8s-monitor                  |
| R20 | **Dangling DNS / subdomain takeover** when an app is removed                                                                                                                  | Low                        | Records only through Terraform; remove the `HTTPRoute` and DNS together                                                                                                                                                                                                                                                                                     | Terraform                    |
| R21 | **Availability single points of failure** (OpenWrt, single uplink, dynamic IP change)                                                                                         | Low                        | DDNS TTL 60 s, checked every 5 min; if the backup WAN has its own public IP, add it as a CloudFront origin-group secondary; documented rollback (§10)                                                                                                                                                                                                       | OpenWrt, CloudFront          |
| R22 | **Home IP disclosure** via the public `origin.` record                                                                                                                        | Low                        | Accept: the home IP is no longer the attack surface because R1/R2 controls drop non-CloudFront traffic; avoid other records that point at the house                                                                                                                                                                                                         | Route 53                     |

## 9. Implementation plan

Run the phases in order. Each ends with a verification gate. **None of these steps has been run.**

### Phase 0: prerequisites (owner, by hand)

1. Run the public IPv4 / CGNAT check and the global IPv6 check (§1, §6). If behind CGNAT, choose A6
   or D first.
2. AWS account:
   - confirm it is on a paid account plan
   - root MFA, delete root access keys; create the owner IAM user and MFA-gated roles (§17.3)
   - Budget alert at $3/month, CloudTrail. Cost Explorer stays disabled (owner decision)
3. Rotate the MinIO root credential and scrub `envs/lab/backend.tf` (R12).
4. Register the `.com` in the Route 53 console (a purchase, so do it by hand): auto-renew **on**,
   transfer lock **on**, privacy **on**. Keep the auto-created hosted zone; it is attached to the
   CloudFront Free plan in Phase 1.

### Phase 1: Terraform stack `stacks/aws-edge` (papita-terraform-proxmox-lab)

> Option-A resource list. For the chosen option H, see **§19** (Terraform scope, stacks, state
> layout, order and handoffs).

New files:

- `stacks/aws-edge/README.md`
- `stacks/aws-edge/infra/{versions.tf,providers.tf,variables.tf,main.tf,outputs.tf,backend.hcl.example}`
- `providers.tf`: default `hashicorp/aws` in **`us-east-2`** (VPC, EC2, SSM, Cognito) plus an aliased
  `aws.us_east_1` provider used only for the CloudFront ACM certificate, authenticated with a
  scoped IAM key from the GitHub Environment (Amendment A). No `route53domains`.
- `main.tf`:
  - **Domain and DNS:** import the zone as `aws_route53_zone`; `aws_route53domains_registered_domain`
    (name servers, lock, auto-renew, privacy); CAA records; DNSSEC via `aws_kms_key` +
    `aws_route53_key_signing_key` + `aws_route53_hosted_zone_dnssec`, with the DS record on the
    registered domain.
  - **Certificate:** `aws_acm_certificate` for `*.example.com` + `example.com`, DNS-validated.
  - **Distribution:** `aws_cloudfront_distribution` with alias `*.example.com` and origin
    `origin.example.com`:
    - `https-only`, TLSv1.2
    - custom origin header `X-Origin-Verify`
    - managed policies only, referenced by the IDs in §2: `CachingDisabled` default,
      `CachingOptimized` on `/_next/static/*`, `AllViewer`, `SecurityHeadersPolicy`
    - viewer `redirect-to-https`, `TLSv1.2_2021`
  - **WAF:** `aws_wafv2_web_acl` (scope `CLOUDFRONT`, ≤ 5 rules): 2 IP rate-based rules, AWS
    IP-reputation, optional geo.
  - **Cognito:** `aws_cognito_user_pool` (Essentials, `AllowAdminCreateUserOnly`, MFA `ON` with TOTP)
    - `aws_cognito_user_pool_domain` (prefix domain, free) + `aws_cognito_user_pool_client`
      (confidential, code flow, callback `https://piggies.example.com/oauth2/callback`).
  - **IAM:** two scoped IAM users + policies for cert-manager and DDNS (R10).
  - **Records and budget:** ALIAS records per app; `aws_budgets_budget`.
- Flat-rate Free plan subscription and zone attachment: Terraform support is unconfirmed. Assume a
  one-time console step and record it in the README.
- Register the stack in `connectors/stacks.registry.yaml` as a new spoke `aws-edge` with
  `fixture: true`, `live: true`.
- `connectors/iac.schema.json:54` has no AWS asset type. Either add a stack kind that skips the
  `WorkloadRequest` manifest, or extend the schema.
- `.github/workflows/reusable-iac.yml`, for `aws-edge` only: `permissions: id-token: write`,
  `aws-actions/configure-aws-credentials`, and the MinIO creds moved off the `AWS_*` env vars (R11).
- `policy/iac` checks:
  - origin protocol `https-only`
  - viewer TLS ≥ 1.2
  - `CachingDisabled` on the default behavior
  - every alias has a matching `HTTPRoute` host list entry

Gate: `terraform plan` is clean in both fixture and live; the reviewer approves via `terraformer apply`.

### Phase 2: cluster public edge (`stacks/k8s-ha/addons/edge/`)

- `README.md`: apply order, in the same style as `stacks/k8s-ha/addons/README.md`.
- Gateway API CRDs v1.6.x + **Envoy Gateway v1.9.x** (pin the image digest). Then `GatewayClass` and `Gateway public`:
  - MetalLB IP `172.16.30.51`, pinned with an `EnvoyProxy` `envoyService.annotations` entry `metallb.io/loadBalancerIPs: 172.16.30.51`
  - an HTTPS listener for `*.example.com` that terminates with the cert-manager wildcard
  - 2 Envoy replicas spread across `k8s-worker-01`/`k8s-worker-02`, with requests lowered to about 50m / 128Mi
- cert-manager (pinned) + `ClusterIssuer letsencrypt-route53` (DNS-01, `hostedZoneID` set) +
  `Certificate` `*.example.com`.
- DDNS `CronJob` every 5 minutes, updating `origin.example.com` with the DDNS IAM principal. The
  alternative is the OpenWrt `ddns-scripts` Route 53 provider.
- Shared policy objects, owned by the hub so apps can't weaken them:
  - `SecurityPolicy` OIDC → Cognito
  - `BackendTrafficPolicy` local rate limit (the limit applies per replica, so set it at half the target)
  - header-match template
- Secrets (`route53-certmanager`, `route53-ddns`, `origin-verify`, `cognito-client`) are created
  out-of-band; the docs record names only.
- Update the `metallb-pool.yaml` comments and the `README.md` table to reserve `.51` for the public
  plane.
- Before a second public app: a CNI that enforces `NetworkPolicy` + default-deny (R13).

Gate: from the LAN,

```bash
curl --resolve piggies.example.com:443:172.16.30.51 https://piggies.example.com/
```

Without the secret header the response is 404; with the header it redirects to Cognito.

### Phase 3: router (papita-proxmox-lab)

- `deploy/docs/openwrt-public-edge.md`:
  - The ISP DMZ points at the OpenWrt WAN, and the OpenWrt WAN zone rejects by default.
  - `ipset cloudfront_origin` (v4, and v6 for A6) is refreshed daily from `ip-ranges.json`
    (`service == "CLOUDFRONT_ORIGIN_FACING"`).
  - There is a single DNAT `wan:443 → 172.16.30.51:443` with `src_ip` in that set, and no other
    forwards.
  - If the OpenWrt MCP (`mcp/openwrt-mcp`) is used to apply, keep it read-only by default.

Gate: an external scan of the home IP shows only 443, and 443 is filtered for non-CloudFront
sources.

### Phase 4: Piggies app (Piggies-VetPharma-Track)

- `templates/frontend-deployment.yaml`: add `frontend.extraEnv` (or explicit values) for
  `PUBLIC_APP_ORIGIN` and `SESSION_COOKIE_SECURE`.
- New `templates/httproute.yaml`, gated by `gateway.enabled`: `parentRefs: public`, hostname,
  header match on `X-Origin-Verify`. The OIDC `SecurityPolicy` comes from the hub (Phase 2).
- New `values.public.yaml`:
  - `gateway.enabled: true`
  - `PUBLIC_APP_ORIGIN=https://piggies.example.com`
  - `SESSION_COOKIE_SECURE=true`

  Add it to the `values_files` in `.papita/helm.yaml` and set `gates.require_image_digest: true`
  there.

- The existing Ingress stays as the LAN path (`piggies.lab.papita`).
- App hardening: disable the FastAPI docs outside dev; sanitize proxy path segments (R14).
- Hub `connectors/helm.clients.registry.yaml`: add `public_host: piggies.example.com`.

Gate: the tests in §10.

### Onboarding the next app

For each new app:

1. Add one `HTTPRoute` on `public` (header match + hub OIDC policy).
2. Add one ALIAS record, or rely on the wildcard.
3. Add one Cognito callback URL.
4. Set the app's public-origin and secure-cookie settings.

No new distribution, cert, router rule or AWS cost (up to the Free plan's 1M requests/month, shared
across apps).

## 10. Verification and rollback

Verification (all must pass before sharing the URL):

- `https://piggies.example.com` → Cognito login → MFA → app login → dashboard.
- Direct `https://<home-ip>` and `https://origin.example.com` from a non-CloudFront host → timeout.
- A request reaching the Gateway without the secret header → 404.
- Headers include HSTS, `X-Content-Type-Options`, frame protection and no `Server` version leak.
- `Set-Cookie: vp_session` has `Secure; HttpOnly; SameSite=Strict`.
- Two users never see each other's data through CloudFront (cache disabled).
- `/docs`, `/openapi.json` and `/api/proxy/%2e%2e/...` do not reach FastAPI docs.
- `dig +dnssec example.com` validates; CAA is present.
- A test Budget alert is received.

Rollback, fastest first:

1. Disable the OpenWrt DNAT rule. The origin is unreachable immediately.
2. Disable the CloudFront distribution (a Terraform var).
3. Delete the app's `HTTPRoute`. The app is LAN-only again at `piggies.lab.papita`.

## 11. Total AWS budget roll-up

All figures are USD per year in us-east-1 (pre-Amendment A; recompute for `us-east-2` and the Free-plan design), before tax. Data transfer stays within the 100 GB/month
free allowance.

| Item                                                                                   | A: home port-forward  | H: hybrid Tailscale relay (§13)                    |
| -------------------------------------------------------------------------------------- | --------------------- | -------------------------------------------------- |
| `.com` in Route 53                                                                     | 16.00                 | 16.00                                              |
| Hosted zone (attached to the CloudFront Free plan)                                     | 0                     | 0                                                  |
| CloudFront Free plan, WAF, ACM                                                         | 0                     | 0                                                  |
| Cognito Essentials (≤ 10k MAU)                                                         | 0                     | 0                                                  |
| S3 state bucket (SSE-S3, versioned) + CloudTrail S3 data events (§12)                  | ≈ 1.00                | ≈ 1.00                                             |
| Budgets notifications, CloudTrail management events                                    | 0                     | 0                                                  |
| EC2 t4g.nano, 1-yr Standard RI no upfront                                              | —                     | 22.78                                              |
| Root volume: AL2023 **minimal** AMI, 2 GiB gp3 ($1.92), vs standard AMI ~8 GiB ($7.68) | —                     | 1.92 (7.68)                                        |
| Internet gateway; IPv6 address (no public IPv4)                                        | —                     | 0                                                  |
| Tailscale Personal                                                                     | —                     | 0                                                  |
| **Subtotal**                                                                           | **≈ 17**              | **≈ 41.70** (≈ 47.50 with the standard AMI)        |
| DNSSEC KMS key                                                                         | +12 → **≈ 29**        | ≈ 53.70: still over the cap                        |
| Taxes (VAT/GST where your country applies it to AWS)                                   | on top                | on top: a 19% rate would turn ≈ 41.70 into ≈ 49.60 |
| Customer managed KMS key for state                                                     | +12 (not recommended) | doesn't fit                                        |

## 12. Terraform state: versioned S3 instead of MinIO

### 12.1 Current state (checked in repo)

- **Backend (2026-10-19):** AWS S3 bucket `papita-project-tfstate-946033678981-us-east-2-an`,
  SSE-S3, public access blocked, TLS required, `use_lockfile = true`. CI Terraform is **1.11.4**.
  See `docs/STATE.md`.
- **Cross-stack reads:** `stacks/{k8s-ha,k8s-monitor,misc-core}/infra/main.tf` read the hub state
  via `terraform_remote_state` from that same bucket.
- **Single location:** the state lives on the same site, and the same quorum device, as the
  infrastructure it describes. One site loss takes both.

### 12.2 Cost (state bucket in `us-east-2`)

Assumptions: 6 state files × 5 MB; 200 runs/month, each 10 GET + 3 PUT + 5 LIST; noncurrent
versions kept for the last 30 or 90 days.

| Item                                                       | SSE-S3 (recommended) | SSE-KMS, customer managed key                        |
| ---------------------------------------------------------- | -------------------- | ---------------------------------------------------- |
| Storage, $0.023/GB-month (current + noncurrent ≈ 0.9–3 GB) | $0.26–0.83/yr        | same                                                 |
| PUT/LIST $0.005/1k, GET $0.0004/1k                         | ≈ $0.11/yr           | same                                                 |
| Lifecycle expiration, DELETE requests, lock deletes        | $0                   | $0                                                   |
| Data out (≪ 100 GB/month free allowance)                   | $0                   | $0                                                   |
| KMS key                                                    | —                    | $12/yr (rising to $24–36/yr with automatic rotation) |
| CloudTrail S3 data events, $0.10/100k (≈ 3,600/month)      | ≈ $0.04/yr           | same                                                 |
| **Total**                                                  | **≈ $0.40–1/yr**     | **≈ $12.5–37/yr**                                    |

Sources:

- [S3 pricing](https://aws.amazon.com/s3/pricing/). Its rate tables didn't render; the $0.023 and
  $0.005 rates were confirmed from an
  [AWS cost example](https://docs.aws.amazon.com/solutions/latest/live-streaming-on-aws-with-amazon-s3/cost-example-1.html).
  Re-check in the AWS calculator.
- [KMS pricing](https://aws.amazon.com/kms/pricing/)
- [CloudTrail pricing](https://aws.amazon.com/cloudtrail/pricing/)
- [Lifecycle expiration](https://docs.aws.amazon.com/AmazonS3/latest/userguide/lifecycle-expire-general-considerations.html)

**Recommendation: SSE-S3.** It is the free default since January 2023
([FAQ](https://docs.aws.amazon.com/AmazonS3/latest/userguide/default-encryption-faq.html)). Access
control is enforced by IAM and the bucket policy, which is where the real protection lives. A
customer managed KMS key costs $12+/yr, competes with DNSSEC and the relay (§13) for the $50 budget,
and only adds a second policy layer. If you want client-side encryption, that's an OpenTofu feature
(1.7+, [docs](https://opentofu.org/docs/language/state/encryption/)) that Terraform doesn't have.
It's out of scope unless you switch tools.

### 12.3 MinIO vs S3

| Concern               | MinIO today                                                                                                                 | Versioned S3                                                          |
| --------------------- | --------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------- |
| Durability / off-site | single node on the QDevice, same site as the lab                                                                            | 11 nines, off-site from the lab                                       |
| Locking               | none configured                                                                                                             | `use_lockfile = true` (Terraform ≥ 1.11; DynamoDB locking deprecated) |
| History / undo        | depends on MinIO versioning (not documented)                                                                                | versioning plus lifecycle: keep ≥ 30 noncurrent versions or 90 days   |
| Transport             | `http` on the LAN (Tailscale-encrypted only on the Tailscale path)                                                          | TLS required (bucket policy denies `aws:SecureTransport = false`)     |
| CI credentials        | static MinIO keys passed as `AWS_*` env vars                                                                                | short-lived GitHub OIDC role, no static keys                          |
| Audit                 | MinIO logs, if enabled                                                                                                      | CloudTrail data events (≈ $0.04/yr)                                   |
| Dependency            | works offline from the internet                                                                                             | plan/apply need internet + AWS                                        |
| Support               | S3-compatible is "best effort" in Terraform ([backend docs](https://developer.hashicorp.com/terraform/language/backend/s3)) | the officially tested target                                          |
| Cost                  | $0 (hardware already owned)                                                                                                 | ≈ $1/yr                                                               |

### 12.4 Risks and mitigations

| ID  | Risk                                                                                  | Mitigation                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| --- | ------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| S1  | **State holds secrets** (Cognito client secret, any generated keys, guest attributes) | Never create long-lived IAM access keys with `aws_iam_access_key`: create them out-of-band, or use IAM Roles Anywhere. Mark variables `sensitive`. The bucket policy allows only the two Terraform roles + break-glass; Block Public Access and `BucketOwnerEnforced` (both defaults)                                                                                                                                                                                                                                                                                                                               |
| S2  | **Accidental or malicious deletion** of the bucket or versions                        | Versioning; `prevent_destroy` on the bucket; bucket policy denies `s3:DeleteBucket`, `s3:PutBucketVersioning` and `s3:DeleteObjectVersion` to everyone except the break-glass role. Optional Object Lock in **governance** mode: overwrites still work (each creates a new version), but lifecycle can't expire locked versions, so storage grows ([docs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/object-lock.html)). Skip MFA Delete: it is root/CLI-only and incompatible with lifecycle rules ([docs](https://docs.aws.amazon.com/AmazonS3/latest/userguide/MultiFactorAuthenticationDelete.html)) |
| S3  | **Lock contention or a stale `.tflock`** after a crashed run                          | `terraform force-unlock` runbook; CI `concurrency` groups per stack; a plan-only role can write only `*.tflock`                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                     |
| S4  | **Bootstrap chicken-and-egg** (the bucket is managed by Terraform)                    | A tiny `stacks/aws-bootstrap` (bucket, policy, lifecycle, OIDC provider, Terraform roles) whose **own state stays in MinIO**. It rarely changes, and losing it is recoverable by import                                                                                                                                                                                                                                                                                                                                                                                                                             |
| S5  | **Internet/AWS outage blocks lab changes**                                            | Keep MinIO as a **nightly read-only mirror** of the bucket (`mc mirror` or `aws s3 sync` from the runner). Break-glass is `terraform init -reconfigure` against the mirror, with locking disabled and only one operator                                                                                                                                                                                                                                                                                                                                                                                             |
| S6  | **AWS account compromise exposes all lab state** (IPs, topology, guest config)        | Account guardrails from §14; state reads only through roles assumable from this repo's OIDC subject                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| S7  | **Migration error** (split brain between MinIO and S3)                                | Freeze CI and run one stack at a time: `terraform init -migrate-state -force-copy`, then `terraform plan` must show no changes. Keep the MinIO objects read-only for 30 days                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| S8  | **Noncurrent version cost creep**                                                     | Lifecycle `NoncurrentVersionExpiration` (`NoncurrentDays: 90`, `NewerNoncurrentVersions: 30`), plus abort incomplete multipart uploads after 7 days                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |

### 12.5 Migration plan

1. Bump Terraform to **≥ 1.11** everywhere: every workflow `terraform_version: "1.9.8"`, and
   `required_version` in `envs/lab` and each `stacks/*/infra`. Regenerate the lock files.
2. Create `stacks/aws-bootstrap` (local or MinIO state):
   - S3 bucket `papita-tfstate-<account-id>` with versioning, SSE-S3, a TLS-only and
     principal-restricted bucket policy, lifecycle rules, and `prevent_destroy`
   - the GitHub OIDC provider
   - roles `papita-tf-plan` / `papita-tf-apply` (§14)
3. Backend config for each stack:
   - Remove the MinIO `endpoints` and `skip_*` flags from `backend.hcl.example` and `envs/lab`.
   - Add `use_lockfile = true`.
   - Authenticate through the OIDC role. MinIO credentials leave the `AWS_*` env vars.
4. Freeze `terraformer apply`. Migrate the hub (`proxmox-lab/lab/terraform.tfstate`) first, then each
   `clients/<id>/lab/terraform.tfstate`. Update the `terraform_remote_state` blocks in the three
   spoke stacks to the S3 bucket with no custom endpoint.
5. Verify that every stack's plan shows no changes. Set up the nightly S3 → MinIO mirror. Update
   `docs/STATE.md` and `docs/RUNNER.md`.

## 13. Hybrid edge: Tailscale between AWS and the lab

### 13.1 Exit node, or something else?

Neither "Tailscale as an exit point to AWS" nor "AWS connecting to an exit node in the cluster" is
the right tool. An **exit node** carries a device's _default route_: all of its internet traffic. An
AWS exit node would send the lab's internet traffic through AWS (paid egress past 100 GB). An exit
node in the cluster would send AWS traffic out through the home IP. Neither creates a scoped
private link.

The right tools are:

- **subnet routers**, for site-to-site
- **tagged nodes and services with deny-by-default grants**, for app-to-app

Sources: [site-to-site](https://tailscale.com/kb/1214/site-to-site),
[subnets](https://tailscale.com/kb/1019/subnets),
[app connectors](https://tailscale.com/kb/1281/app-connectors).

| Pattern                                                       | What it does                 | Fit                             |
| ------------------------------------------------------------- | ---------------------------- | ------------------------------- |
| Exit node in AWS                                              | lab default route → AWS      | ✗ wrong scope, paid egress      |
| Exit node in the cluster                                      | AWS default route → home IP  | ✗ wrong scope, exposes the lab  |
| App connector                                                 | routes by SaaS domain        | ✗ not a site-to-site link       |
| **Tagged service + grants** (AWS relay → one cluster Service) | one port on one service      | **✓ edge relay (Tier 1)**       |
| **Subnet routers both sides + grants**                        | VPC CIDR ↔ selected lab /32s | ✓ future AWS workloads (Tier 2) |

### 13.2 Recommended topology (option H)

```mermaid
flowchart LR
  U[Known user] --> CF[CloudFront Free plan<br/>WAF · ACM]
  CF -->|HTTPS to origin.example.com AAAA<br/>SG: CloudFront IPv6 origin-facing only| R[EC2 t4g.nano relay<br/>IPv6-only · IGW · no public IPv4<br/>L4 TCP passthrough, no TLS keys<br/>tag:aws-edge]
  R -->|WireGuard tailnet<br/>grant: tag:aws-edge → tag:k8s-public-gw tcp:443 only| TS[Tailscale operator proxy<br/>exposes Envoy Gateway Service<br/>tag:k8s-public-gw]
  TS --> GW[Envoy Gateway public<br/>LE wildcard cert · secret header · Cognito OIDC]
  GW --> FE[piggies frontend]
  ADM[Admins via OpenWrt subnet route] -.LAN only.-> NGX[ingress-nginx .50]
```

**Tier 1, the public edge relay.** It replaces the home port-forward.

- **The relay instance:** EC2 **t4g.nano**, AL2023 arm64, in an **IPv6-only subnet** with a regular
  **internet gateway**. The IGW has no hourly charge. An _egress-only_ gateway would block
  CloudFront's inbound connections, so it can't be used
  ([docs](https://docs.aws.amazon.com/vpc/latest/userguide/egress-only-internet-gateway.html)).
- **No public IPv4.** That avoids the $43.80/yr IPv4 charge.
- **CloudFront origin:** `origin.example.com` → the relay's `AAAA` record, with
  `IpAddressType = ipv6` (supported since 2025-09).
- **Security group:**
  - inbound `tcp/443` only from the AWS managed prefix list
    `com.amazonaws.global.ipv6.cloudfront.origin-facing`
  - outbound only what Tailscale needs: TCP 443, UDP 3478 and UDP 41641
    ([ports](https://tailscale.com/kb/1082/firewall-ports))
- **L4 passthrough:** the relay forwards TCP/443 to the lab Gateway's tailnet address (HAProxy in
  `mode tcp`, or `socat`). TLS terminates **in the lab**, so the relay never holds certificates or
  sees plaintext.
- **Lab side:** the Tailscale Kubernetes operator exposes only the Envoy Gateway Service to the
  tailnet as `tag:k8s-public-gw`. Compose edge-gw guests keep that same tag. After the dual-upstream
  relay replace, HAProxy prefers MagicDNS `k8s-public-gw` and uses `edge-a`/`edge-b` only as
  health-checked backups. After join, backends are pinned to Tailscale IPv4 addresses so HAProxy
  does not depend on MagicDNS at start. Unresolved names stay with `init-addr none`. Until that
  replace, the live relay still uses MagicDNS backend names.
  The relay can reach that tag on TCP/443 and nothing else. No OpenWrt subnet route is involved.
- **Effect on the rest of this doc:**
  - The home router needs **zero inbound ports**. The OpenWrt DNAT rule, the ipset refresh, the DDNS
    CronJob and its IAM key are all dropped (Phase 3 becomes "no change").
  - R1 (origin bypass to the home IP), R21 (dynamic-IP availability) and R22 (published home IP)
    disappear.
  - The CGNAT question no longer matters.
  - The secret-header check stays at the Gateway as defense-in-depth.

**Tier 2, private AWS ↔ lab routing.** Only when an AWS workload actually needs a lab service, or
the reverse:

- The relay additionally advertises the VPC CIDR as a subnet router. Turn off source/dest check on
  its ENI and add a VPC route for `100.64.0.0/10` → the relay ENI.
- An in-cluster `Connector` advertises only the specific lab `/32`s needed.
- Grants are added per port in each direction. Route approval goes through `autoApprovers` for
  `tag:aws-edge` only.
- **Never** grant `tag:aws-edge` the existing `172.16.0.0/16` route.

### 13.3 Path quality

- **Repo evidence:** lab nodes "have AAAA for tailscale.com but no IPv6 default route"
  (`papita-proxmox-lab/deploy/docs/setup-pve-node.usage.txt:70-71`). The lab is IPv4-only
  today, so **the H service path will always be DERP-relayed** until the lab gets IPv6.
- **Direct path:** if the lab has global IPv6, the relay and lab connect directly over IPv6.
- **Relayed path:** if the lab is IPv4-only (and possibly behind CGNAT) and the relay is IPv6-only,
  they share no address family. Traffic goes through Tailscale **DERP**, which is dual-stack and
  bridges v4 and v6. It stays end-to-end WireGuard-encrypted, but DERP has "limited quality of
  service" with no published cap ([DERP](https://tailscale.com/kb/1232/derp-servers),
  [connection types](https://tailscale.com/kb/1257/connection-types)). That's fine for a
  low-traffic app; expect added latency.
- **The only way to guarantee a direct path** without lab IPv6 is a public IPv4 on the relay, at
  +$43.80/yr, which breaks the budget.
- **IPv6-only nodes:** the Tailscale control plane has IPv6 (`2606:B740:49::/48`), so tailscaled
  works on them.

### 13.4 Tailscale facts (checked 2026-10-16)

| Item                                  | Value                                                                                                | Source                                                                                                                       |
| ------------------------------------- | ---------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------- |
| Personal plan                         | $0, up to 6 users; 50 tagged resources included                                                      | [pricing](https://tailscale.com/pricing)                                                                                     |
| Subnet router / exit node on Personal | listed under basics; per-plan cell didn't render                                                     | **UNVERIFIED**                                                                                                               |
| Configuration audit logs              | all plans, 90 days                                                                                   | [audit](https://tailscale.com/kb/1203/audit-logging)                                                                         |
| Network flow logs, log streaming      | Premium/Enterprise only                                                                              | [log streaming](https://tailscale.com/docs/features/logging/log-streaming)                                                   |
| Tailnet Lock vs device approval       | mutually exclusive; Lock needs ≥ 2 signing nodes                                                     | [Tailnet Lock](https://tailscale.com/kb/1226/tailnet-lock), [device approval](https://tailscale.com/kb/1099/device-approval) |
| Tagged devices                        | key expiry **disabled** by default                                                                   | [tags](https://tailscale.com/kb/1068/tags)                                                                                   |
| Auth keys                             | one-off / reusable / ephemeral / pre-approved / tagged; max 90 days                                  | [auth keys](https://tailscale.com/kb/1085/auth-keys)                                                                         |
| Workload identity federation          | GA on all plans (incl. GitHub Actions OIDC); beta for the k8s operator                               | [WIF](https://tailscale.com/docs/features/workload-identity-federation)                                                      |
| K8s operator OAuth                    | scopes Devices/Core, Keys/Auth Keys, General/Services (write); tag `tag:k8s-operator` owns `tag:k8s` | [install](https://tailscale.com/docs/kubernetes-operator/install-operator)                                                   |
| Linux defaults                        | `--accept-routes` off, SNAT on, `--ssh` off, not an exit node                                        | [tailscale up](https://tailscale.com/kb/1241/tailscale-up)                                                                   |
| AWS-native links for comparison       | Site-to-Site VPN ≈ $438/yr; Client VPN ≥ $876/yr; Verified Access ≈ $2,365/yr per app                | [VPN](https://aws.amazon.com/vpn/pricing/), [Verified Access](https://aws.amazon.com/verified-access/pricing/)               |

### 13.5 Hardening

| ID  | Risk                                                                                                                                                                                                                                                                      | Mitigation                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| --- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| T1  | **Relay inherits broad LAN access.** Existing grants give `tag:auth-client`, `tag:pfsense-oldtimers-client`, `tag:private-node` and `tag:pve-oldtimers-cluster` **all ports on `172.16.0.0/16`** (`papita-proxmox-lab/deploy/docs/tailscale-pfsense-lan.usage.txt:86-91`) | New dedicated tags `tag:aws-edge` and `tag:k8s-public-gw` that are in no existing grant. Single grant `tag:aws-edge → tag:k8s-public-gw:tcp/443`. Add a policy `tests` block asserting `tag:aws-edge` **cannot** reach `172.16.0.0/16`, `tag:private-node` or any `:22`/`:8006`/`:9000`                                                                                                                                                                                                                                                                                                                                                     |
| T2  | **Existing over-broad grants** (pre-existing risk)                                                                                                                                                                                                                        | Narrow each `→ LAN_CIDR *` grant to the hosts and ports actually used. Keep the OpenWrt `/16` route for admins only                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| T3  | **Relay compromise**                                                                                                                                                                                                                                                      | L4 passthrough only (no TLS keys or app secrets on the box); IMDSv2 required, hop limit 1; instance role `papita-relay` with a **custom** Session Manager minimum + the T4 identity permissions, not `AmazonSSMManagedInstanceCore` (§17.3); SG as in §13.2; immutable rebuilds (new AMI + one-off key) instead of in-place patching; automatic security updates                                                                                                                                                                                                                                                                            |
| T4  | **Auth key leakage** (user data is readable via `ec2:DescribeInstanceAttribute`)                                                                                                                                                                                          | **Preferred:** no auth key at all. Use Tailscale workload identity federation with a custom issuer from **AWS IAM outbound identity federation** (Nov 2025, no cost; `sts:GetWebIdentityToken`; subject = the relay's IAM role ARN). Caveat: STS must be called on the dual-stack endpoint `sts.us-east-2.api.aws` from IPv6-only, and Tailscale client support for that is **UNVERIFIED**. **Fallback:** a one-off, tagged, pre-approved key with ≤ 1-day expiry in an SSM SecureString, read once at boot and then deleted (the instance role needs `ssm:GetParameter`/`DeleteParameter` on that one parameter only). Never reusable keys |
| T5  | **Rogue node joins the tailnet**                                                                                                                                                                                                                                          | Enable **Tailnet Lock** with ≥ 2 signing nodes (e.g. admin workstation + one PVE node); keep the 10 disablement secrets offline. Lock is exclusive with device approval; availability on Personal needs confirming (the KB wording is ambiguous)                                                                                                                                                                                                                                                                                                                                                                                            |
| T6  | **Admin access path to the relay**                                                                                                                                                                                                                                        | No SSH port, no Tailscale SSH on the relay. Use SSM Session Manager via dual-stack endpoints (agent with `UseDualStackEndpoint`; AWS docs conflict, so test) or EC2 Instance Connect Endpoint (IPv6 since 2025-10). Keep the SSM agent current                                                                                                                                                                                                                                                                                                                                                                                              |
| T7  | **Operator credential misuse**                                                                                                                                                                                                                                            | OAuth client with only the three documented scopes, tag-restricted; move to workload identity federation when it leaves beta; Secret in the `tailscale` namespace, cluster-admin only                                                                                                                                                                                                                                                                                                                                                                                                                                                       |
| T8  | **Exit-node or route drift**                                                                                                                                                                                                                                              | No `--advertise-exit-node` anywhere; no `autogroup:internet` grants; `autoApprovers` only for the specific Tier 2 CIDRs; `--accept-routes` left off on the relay                                                                                                                                                                                                                                                                                                                                                                                                                                                                            |
| T9  | **Detection**                                                                                                                                                                                                                                                             | Flow logs aren't on Personal, so rely on Envoy access logs + CloudFront WAF samples. Configuration audit logs (90 days) + a Tailscale webhook to Alertmanager on device/ACL changes                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| T10 | **Long-lived node keys** (tagged nodes don't expire)                                                                                                                                                                                                                      | Rebuild the relay at least quarterly (new node identity); remove stale devices; re-key the operator on OAuth secret rotation                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                |
| T11 | **CI scope creep**                                                                                                                                                                                                                                                        | Terraform jobs talk to AWS APIs over the public internet with OIDC and don't need the tailnet. Don't add `tailscale/github-action` to AWS jobs. If ever needed, use WIF with the subject pinned to repo + environment                                                                                                                                                                                                                                                                                                                                                                                                                       |
| T12 | **DERP dependency / availability**                                                                                                                                                                                                                                        | Accept for a low-traffic app; monitor with an Envoy probe through CloudFront. Add lab IPv6 later for direct paths                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |

### 13.6 Recommendation

- **Hybrid edge is the stated goal → option H.** About $41.70–47.50/yr before tax (§11): no inbound ports at home, a
  scoped private AWS↔lab link, and it works behind CGNAT.
- **The cost:** no budget left for DNSSEC. Compensate with registrar lock, auto-renew, CAA, root MFA
  and Terraform-managed records.
- **Fallback:** if the headroom ($2.50–8.30 before tax) feels too tight, or the 1-year RI commitment is unwanted, use
  option A (≈ $17–29/yr, needs a public IP) and add Tier 2 later.

Phase changes under H:

- **Phase 1:** add the VPC (IPv6 /56, IPv6-only subnet, IGW, routes), relay SG, launch template, RI
  purchase (manual), SSM parameter and `origin` AAAA record.
- **Phase 2:** add the Tailscale operator + `tag:k8s-public-gw` exposure of the Envoy Gateway
  Service; drop the DDNS CronJob and its IAM user.
- **Phase 3:** no router change, except tightening the existing Tailscale grants (T1/T2) in
  `papita-proxmox-lab`.

### 13.7 Channel separation: maintenance vs service (owner question, 2026-10-16)

**Question:** keep Tailscale as the maintenance channel and use an AWS private link as the service
channel?

**Answer:** separate the channels, yes. Use AWS PrivateLink for the service channel, no.

- **PrivateLink stays inside AWS.** It connects VPC consumers to an endpoint service fronted by an
  NLB. To reach the lab it still needs a VPC↔lab transport, and the only AWS-native one is
  Site-to-Site VPN at ≈ $438/yr.
- **It adds its own charges.** Interface endpoints (≈ $0.01/h per AZ) and an NLB (≈ $0.0225/h).
  These rates are approximate, from memory, **UNVERIFIED**:
  [PrivateLink pricing](https://aws.amazon.com/privatelink/pricing/),
  [ELB pricing](https://aws.amazon.com/elasticloadbalancing/pricing/).
- **Total:** ≈ $500–750/yr, 10–15× the budget, with no security gain over a tag-isolated WireGuard
  path.

Channel split, all at $0 extra:

| Channel                    | Transport                                                 | Identities allowed                                         | Reaches                                                              |
| -------------------------- | --------------------------------------------------------- | ---------------------------------------------------------- | -------------------------------------------------------------------- |
| **Service (data plane)**   | CloudFront → relay → Tailscale                            | `tag:aws-edge` only (no users)                             | `tag:k8s-public-gw:tcp/443` on K8s and Compose edge-gw; nothing else |
| **Maintenance, lab**       | Tailscale (OpenWrt subnet route, user identities)         | admin users / admin-tagged devices; grants narrowed per T2 | specific lab hosts and ports                                         |
| **Maintenance, AWS relay** | **SSM Session Manager** (IAM + CloudTrail), not Tailscale | owner via the MFA-gated `papita-admin` role                | relay shell only                                                     |
| **IaC control plane**      | GitHub OIDC → public AWS APIs                             | `papita-tf-plan` / `papita-tf-apply`                       | AWS APIs; no tailnet                                                 |

Rules that keep the channels apart:

- **No user identity** may reach `tag:aws-edge` over Tailscale. Tailscale SSH stays off on the relay.
- **`tag:aws-edge` must not** reach any maintenance tag or `172.16.0.0/16`. Enforce this with policy
  `tests`.
- **The operator's service proxy is a dedicated tailnet node** (`tag:k8s-public-gw`), separate from
  the OpenWrt admin router. Losing one channel doesn't affect the other.
- **Stronger option: a separate tailnet for the service channel.** The relay and the operator proxy
  would have no path to admin devices at all, even under a policy mistake. It's free, but means two
  tailnets to run, with Tailnet Lock and audit for each. Whether a second tailnet is available on
  Personal is **UNVERIFIED**. Start with the tag isolation above; move to a separate tailnet if the
  policy grows complex.
- **If the budget grows:** a Site-to-Site VPN could replace the Tailscale service channel, and
  Tailscale would then be maintenance-only. That isn't justified at ≤ $50/yr.

## 14. Hardening the Terraform repo once it manages AWS

### 14.1 What the repo has today (checked 2026-10-16)

**Already good:**

- private repo
- `terraformer apply` restricted to OWNER/MEMBER/COLLABORATOR (`.github/workflows/terraformer-apply.yml:52,117`)
- a GitHub Environment for Helm deploys (`papita-lab-helm`, `dispatch-helm-deploy.yml:152`). `terraformer-apply.yml`
  uses **no** Environment, and `dispatch-apply.yml:238` only has a commented `papita-lab-apply` hint
- gitleaks (action, SHA-pinned, **no** config file), Trivy, Checkov, CodeQL, conftest `policy/iac`
  (6 Proxmox-only rules in `workload_request.rego`)
- Dependabot for pip, github-actions, pre-commit, and terraform **for `/envs/lab` only**
- committed provider lock files for `envs/lab`, all 3 stacks and all 8 modules

**Gaps:**

| Gap                                                                 | Evidence                                                                                                                                                                                                                                                                                                          |
| ------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Actions pinned by **tag**, not commit SHA                           | 47 tag pins vs 10 SHA pins (`actions/checkout@v7` ×26, `hashicorp/setup-terraform@v4` ×9, `upload-artifact@v7` ×6, …)                                                                                                                                                                                             |
| No state locking; Terraform 1.9.8                                   | §12.1                                                                                                                                                                                                                                                                                                             |
| **Plan text published** to PR comments and artifacts                | `reusable-iac.yml:280` writes `*.plan.txt`; the artifact upload (~:301-310) also includes `.plan-raw.txt` and `.validate.txt`, with **no `retention-days`** (repo default, 90 days unless changed); the sticky comment embeds the last **200 lines** of the plan body (`:332-346`)                                |
| Long-lived, non-ephemeral runner as a user service on a workstation | `docs/RUNNER.md:86` (`papita-lab-Nkwn-PC`, `papita-lab-runner.service`)                                                                                                                                                                                                                                           |
| MinIO creds in `AWS_*` env vars                                     | `reusable-iac.yml:233,264,473`                                                                                                                                                                                                                                                                                    |
| Committed MinIO root credential reported in a comment               | `envs/lab/backend.tf` (R12; still unconfirmed)                                                                                                                                                                                                                                                                    |
| No CODEOWNERS                                                       | no `.github/CODEOWNERS`                                                                                                                                                                                                                                                                                           |
| `terraformer apply` has no Environment gate                         | `terraformer-apply.yml` (author-association check only)                                                                                                                                                                                                                                                           |
| Terraform pinned to 1.9.8 in ~20 places                             | `terraform.yml:80,142,157,169,196,216`; input defaults in `reusable-iac.yml:78`, `tf-apply.yml:14`, `tf-plan.yml:19`, `tf-validate.yml:14`, `terraformer-plan.yml:13`; `terraformer.yaml:15,27,40,56`; `.github/scripts/terraformer_resolve.py:159`; `required_version >= 1.9.0` in envs/lab, 3 stacks, 8 modules |
| Addon manifests fetched without integrity checks                    | `stacks/k8s-ha/addons/README.md:23` (`kubectl apply -f https://raw.githubusercontent.com/...`)                                                                                                                                                                                                                    |

### 14.2 Controls to add

| #   | Control                                                                                                                                                                                                                                            | Detail                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                  |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| H1  | **GitHub OIDC, three roles, no static AWS keys** (full inventory in §17.3). **Superseded by Amendment A:** OIDC providers are denied on the Free plan, so use three scoped IAM users in GitHub Environments with the same permissions and boundary | `papita-tf-plan`: trust `token.actions.githubusercontent.com:sub` = `repo:Elmorralito/papita-terraform-proxmox-lab:pull_request`; read-only to the managed services, plus state `GetObject` and `.tflock` Put/Delete. `papita-tf-apply`: trust `sub` = `repo:…:environment:papita-lab-aws` only; write to the managed services and state. Both get `aud = sts.amazonaws.com`, max session 1 h, `aws:RequestedRegion` limited to `us-east-2` (global services and `us-east-1` for the ACM certificate are excepted by the condition design), and a **permissions boundary** that denies `iam:*` outside `arn:aws:iam::<acct>:role/papita-*` and `user/papita-*`, plus `organizations:*`, `account:*` and billing actions |
| H2  | **New GitHub Environment `papita-lab-aws`**                                                                                                                                                                                                        | Required reviewer = owner; deployment branches = `main` only; holds no secrets (OIDC needs none)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                        |
| H3  | **Separate runner label for AWS jobs**                                                                                                                                                                                                             | A dedicated `papita-aws` runner in its own LXC (not the workstation), with `--ephemeral`, re-registered per job by a small wrapper, and no Proxmox/MinIO secrets on it. Then a compromised Proxmox job can't assume AWS roles, and vice versa                                                                                                                                                                                                                                                                                                                                                                                                                                                                           |
| H4  | **Plan output hygiene**                                                                                                                                                                                                                            | Mark every secret-bearing variable `sensitive = true`; values derived from them show as `(sensitive value)`. Examples: `origin_verify_secret`, the Cognito client secret, and anything fed from GitHub secrets. Post only the `terraform show` summary plus a resource-change list for `aws-edge`/`aws-bootstrap`, not the full plan; set artifact retention to 3 days. Add a `grep -E 'AKIA                                                                                                                                                                                                                                                                                                                            | ASIA | -----BEGIN'` guard step that fails the job before commenting |
| H5  | **Pin Actions by SHA**                                                                                                                                                                                                                             | Replace `@vN` with full commit SHAs and keep Dependabot updating them. Add `step-security/harden-runner` (audit mode) or an egress allowlist on the AWS runner                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                          |
| H6  | **Least-privilege workflow tokens**                                                                                                                                                                                                                | `permissions: {}` at workflow level; per-job `contents: read`, `id-token: write` only on AWS jobs, and `pull-requests: write` only on comment jobs                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                      |
| H7  | **CODEOWNERS + branch protection**                                                                                                                                                                                                                 | `.github/CODEOWNERS` covering `stacks/aws-*`, `.github/workflows/`, `policy/`, `connectors/`; required review + status checks on `main`; no force-push; signed commits optional                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                         |
| H8  | **Policy-as-code for AWS**                                                                                                                                                                                                                         | Extend `policy/iac` (conftest on `terraform show -json`): S3 public access blocked, bucket TLS-only, CloudFront `https-only` origin + TLS ≥ 1.2 + `CachingDisabled` default, no `aws_iam_access_key`, no `*:*` IAM statements, required `default_tags`. Run Trivy config on `stacks/aws-*`                                                                                                                                                                                                                                                                                                                                                                                                                              |
| H9  | **Destructive-change guards**                                                                                                                                                                                                                      | `prevent_destroy` on the domain, zone, KMS key (if any), state bucket, Cognito pool and CloudFront distribution. CI fails when a plan contains `delete` on those addresses unless the PR carries a `allow-destroy` label set by the owner                                                                                                                                                                                                                                                                                                                                                                                                                                                                               |
| H10 | **Provider and Terraform pinning**                                                                                                                                                                                                                 | `required_version = "~> 1.11"` (update every pin listed in §14.1); `hashicorp/aws ~> 6.69` (6.69.1 is current; no 7.x); extend Dependabot's terraform ecosystem beyond `/envs/lab` to `stacks/*/infra` and `modules/*`; `terraform providers lock -platform=linux_amd64 -platform=darwin_arm64`                                                                                                                                                                                                                                                                                                                                                                                                                         |
| H11 | **Drift detection**                                                                                                                                                                                                                                | Weekly scheduled plan using `papita-tf-plan`, opening an issue on drift                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                 |
| H12 | **AWS account guardrails**                                                                                                                                                                                                                         | CloudTrail (management events free; S3 data events on the state bucket ≈ $0.04/yr); Budgets alert at $3/month; root MFA, no root keys; humans use MFA-gated IAM roles (§17.3); account-level S3 Block Public Access; IAM password policy. IAM Access Analyzer and GuardDuty are out of scope on the new AWS experience (2026-10-19)                                                                                                                                                                                                                                                                                                                                                                                     |
| H13 | **Secret scanning on the new surface**                                                                                                                                                                                                             | Add a `.gitleaks.toml` (none exists; the action runs with defaults) with AWS key and Cognito secret patterns; enable GitHub push protection (if available for private repos on your plan — **UNVERIFIED**)                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                              |
| H14 | **Fix the existing items**                                                                                                                                                                                                                         | Rotate and purge the MinIO credential (R12); move MinIO creds out of `AWS_*` env vars before adding the AWS provider                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                                    |

## 15. Open questions / unverified

- **Decided:** option H; channels split per §13.7.
- **Existing AWS link?** None. The account is greenfield (owner, 2026-10-16); EFS over the tailnet is
  planned only and would be a Tier 2 consumer of the relay, with its own budget.
- **Tailscale Personal plan details:** subnet-router and Tailnet Lock availability. The KB wording
  is ambiguous; check in the admin console.
- **SSM Session Manager on an IPv6-only instance:** AWS docs conflict. Test before relying on it;
  EC2 Instance Connect Endpoint is the fallback.
- **Data transfer from the relay to CloudFront:** whether AWS-origin → CloudFront transfer is free
  for an EC2 custom origin. It is within the 100 GB/month allowance regardless.
- **S3 request rates** came from an AWS cost example (the pricing table didn't render). Re-check in
  the AWS calculator.

- Public IPv4 vs CGNAT on the ISP side, and global IPv6 availability. Does the "active/passive
  backup" WAN have its own public IP (affects DDNS and origin failover)?
- Whether the account is on the AWS _Free_ account plan, which blocks flat-rate plan subscription.
- Free-plan details that aren't documented: wildcard alternate names (fallback: one alternate name
  per app), origin custom headers (not on the unsupported list, so likely allowed), DNSSEC on a
  plan-attached zone, and Terraform support for plan subscription. Check in the console before
  Phase 1. If origin custom headers turn out to be blocked, add the header with a CloudFront
  Function on viewer requests (included in the Free plan); `AllViewer` then forwards it.
- Envoy Gateway OIDC with Cognito isn't in the official docs; test it in Phase 2. Cognito's
  non-standard logout may need `provider.endSessionEndpoint` set to the Cognito `/logout` URL.
- Whether a second login is wanted once Cognito is in place. A future option is to let the app
  trust the OIDC identity.

## 16. Audit (2026-10-16): gaps, improvements, optimizations

The doc was reviewed against the three repos and the owner's decisions (AWS-only, option H,
research-only, ≤ $50/yr). Factual errors were corrected in place (§2, §14.1). The open items below
need a decision or further research.

### 16.1 Corrections applied

| Was                                                 | Now                                                  | Evidence                                                               |
| --------------------------------------------------- | ---------------------------------------------------- | ---------------------------------------------------------------------- |
| "CNI is Flannel" (cited `docs/K8S-HA.md`)           | CNI not recorded; Flannel only appears as an example | `K8S-HA.md:3`, `K8S-BOOTSTRAP.md:132-136`                              |
| Frontend env only `API_ORIGIN`, `PORT`              | also `HOSTNAME=0.0.0.0`                              | `frontend-deployment.yaml:31-37`                                       |
| Cookie flags in `session.ts`                        | set in `auth-http.ts:70-72,82-84`                    | Piggies repo                                                           |
| "GitHub Environments with approvals"                | only Helm has one; `terraformer apply` has none      | `dispatch-helm-deploy.yml:152`, `terraformer-apply.yml`                |
| "Extend `.gitleaks.toml`"                           | no gitleaks config exists                            | `gitleaks.yml` uses defaults                                           |
| Runner at `RUNNER.md:77-86`                         | `RUNNER.md:86`                                       |                                                                        |
| Terraform pins at 3 places                          | about 20 places (§14.1)                              | workflows, `terraformer.yaml`, `terraformer_resolve.py`, `versions.tf` |
| Decision record / options table still recommended A | H marked chosen, A as fallback                       | owner decision                                                         |

### 16.2 Gaps

| #   | Gap                                                                                                                                                                                                         | Impact                                                                                                          | Recommendation                                                                                                                                                                                                                                                                               |
| --- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| G1  | **§§3–10 still describe option A** (DDNS, OpenWrt DNAT, `.51` VIP, A-specific rollback); H appears only as deltas in §13.6                                                                                  | Readers may implement the wrong path                                                                            | Restructure: H as the main narrative, A as an appendix                                                                                                                                                                                                                                       |
| G2  | **The lab has no IPv6 route** (`setup-pve-node.usage.txt:70-71`), so H always relays through DERP                                                                                                           | Added latency and Tailscale "limited QoS" on every request                                                      | State it as a known limitation; track ISP IPv6 as the fix; keep pages light (G6)                                                                                                                                                                                                             |
| G3  | **Resolved (owner, 2026-10-16): no cloud architecture exists yet.** The "AWS EFS over tailnet" notes in `papita-proxmox-lab` (`setup-pve-node.sh:863`, `TIPSNTRICKS.md:1185-1239`) describe a _planned_ use | Greenfield account; the H relay will be the first AWS tailnet node                                              | Treat EFS-over-Tailscale as a future **Tier 2** consumer of the same relay (it would advertise the EFS mount-target subnet). EFS storage/throughput costs are **not** in the $50 roll-up; budget them separately when that work starts. Update the `papita-proxmox-lab` wording to "planned" |
| G4  | **Existing Tailscale exposure on PVE nodes:** `tailscale up --accept-dns --ssh` runs on every node (`setup-pve-node.usage.txt:76`)                                                                          | Tailscale SSH is reachable on all hypervisors; relevant to the maintenance channel                              | Add SSH `check` mode for admins; ensure no grant lets `tag:aws-edge` or `tag:k8s*` reach PVE nodes' Tailscale IPs (`tests` block)                                                                                                                                                            |
| G5  | **Other CloudFront distributions can reach the relay.** The SG allows the shared CloudFront origin-facing list, which includes other customers' distributions                                               | Anyone can create a distribution pointing at `origin.example.com`                                               | The secret `X-Origin-Verify` header is the control against this. Make it mandatory (not optional) and test it explicitly in §10                                                                                                                                                              |
| G6  | **Free plan request budget not estimated.** 1M requests/month counts every request past WAF, including cached static assets                                                                                 | A Next.js app with prefetching can make 20–50 requests per page view; ~5 users × 150 views/day ≈ 0.7–1.1M/month | Long `Cache-Control` on `/_next/static/*` (browser cache), limit `<Link prefetch>`, watch the 50/80/100% emails. A 3× spike in one month doesn't degrade service; sustained excess over 2–3 months may                                                                                       |
| G7  | **IPv6-only dependency reachability unverified end to end**                                                                                                                                                 | Boot or patching may fail without NAT64 (NAT gateway is paid)                                                   | AL2023 repos (S3 dualstack) and all Tailscale endpoints have AAAA (checked by `dig`). SSM and STS need dual-stack endpoints (`*.api.aws`). Test once with `tailscale netcheck` and `dnf check-update`                                                                                        |
| G8  | **Relay identity on recovery or rebuild**                                                                                                                                                                   | A one-off key is gone after first boot                                                                          | Simplified automatic recovery (on by default for t4g, free) keeps the instance ID and addresses. For rebuilds, prefer WIF (T4)                                                                                                                                                               |
| G9  | **State-access role for Proxmox stacks missing.** After moving to S3 (§12), Proxmox jobs on the lab runner also need S3 access, which conflicts with H3's "no AWS power on the Proxmox runner"              | Either over-privileged runners or broken lab stacks                                                             | Add a third role `papita-tf-state-lab`: read/write only `proxmox-lab/*` and `clients/*` keys + `.tflock`, no access to `aws-edge`/`aws-bootstrap` keys (they hold the Cognito secret). Use per-prefix IAM                                                                                    |
| G10 | **Terraform code is code execution.** `terraformer apply` runs PR-head code (providers, `external` data sources, `local-exec`) with whatever role the job holds                                             | A collaborator PR could exfiltrate the apply role                                                               | Gate AWS applies behind the new `papita-lab-aws` Environment; conftest-deny `external` data sources and `local-exec`/`remote-exec` in `stacks/aws-*`; restrict provider sources via `required_providers` + lock-file review                                                                  |
| G11 | **WAF IP-reputation rule may not be allowed** on the Free plan ("Rule Groups" unsupported; the managed list isn't named)                                                                                    | R4 could lose one control                                                                                       | Fallback: two rate-based rules + geo rule + a custom rule blocking non-browser user agents on auth paths                                                                                                                                                                                     |
| G12 | **Cognito email limit:** default sender sends 50 emails/day per account                                                                                                                                     | Fine for a few admin-created users; password resets could stall                                                 | Accept; note in runbook. SES costs extra                                                                                                                                                                                                                                                     |
| G13 | **No data-protection review.** User emails sit in Cognito (us-east-2); app data transits CloudFront/AWS                                                                                                     | Possible legal obligations for personal data                                                                    | Check obligations in your jurisdiction before onboarding real users; out of scope for this doc                                                                                                                                                                                               |
| G14 | **Which AWS account?** `deploy/utils.sh:344` logs in with `$AWS_PROFILE` (default `default`)                                                                                                                | The lab could land in the wrong account                                                                         | Confirm the profile targets the intended personal lab account. Single standalone account for now (no Organization); guardrails come from the permissions boundary and explicit denies (§17.2)                                                                                                |
| G15 | **Dependabot doesn't watch stacks/modules** for Terraform                                                                                                                                                   | Provider drift and missed security updates                                                                      | Add `stacks/*/infra` and `modules/*` directories                                                                                                                                                                                                                                             |
| G16 | **Plan artifacts kept ~90 days** (no `retention-days`)                                                                                                                                                      | Longer exposure of any leaked value                                                                             | `retention-days: 3` (H4)                                                                                                                                                                                                                                                                     |

### 16.3 Optimizations

| #   | Optimization                                                                                                                                                                 | Saving / benefit                                                                                          |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------- |
| O1  | **One AWS tailnet node for everything:** reuse the H relay as the future Tier 2 subnet router (including planned EFS) instead of adding a second instance                    | Avoids a second ≈ $24.70/yr host later                                                                    |
| O2  | **AL2023 minimal AMI, 2 GiB root** (needs the SSM agent installed via dnf)                                                                                                   | $5.76/yr. H drops to ≈ $41.70 (headroom ≈ $8.30, before tax)                                              |
| O3  | **Public Gateway as `ClusterIP`, not a MetalLB VIP**, under H. Envoy's Service is reachable only through the Tailscale operator proxy                                        | Removes LAN reachability of the public plane; frees `.51`; Phase 2 gate tests through the tailnet instead |
| O4  | **WIF instead of auth keys** for the relay (T4) and operator (when GA)                                                                                                       | No secret to rotate or leak                                                                               |
| O5  | **Compute Savings Plan ($26.28/yr) vs Standard RI ($22.78)**                                                                                                                 | +$3.50/yr buys flexibility (instance family/size changes). Stay with the RI unless resizing is likely     |
| O6  | **Drop DDNS + its IAM user + OpenWrt ipset** (H already removes them; make sure Phase 2/3 no longer list them)                                                               | Fewer moving parts, one fewer static AWS key                                                              |
| O7  | **Pin addon manifests by digest / vendor them** (ingress-nginx, MetalLB, Envoy Gateway, cert-manager, Tailscale operator)                                                    | Supply-chain integrity (R17)                                                                              |
| O8  | **Single `policy/iac` bundle for AWS + tailnet policy tests in CI** (Tailscale policy file in git, applied via its GitOps action)                                            | Exposure rules reviewed like code; enforces the §13.7 channel separation                                  |
| O9  | **DNSSEC within budget?** Not reachable under H even with O2 (≈ $53.70 before tax). Only a spot instance with a lower price than the RI, or a larger budget, would make room | Revisit at the RI renewal; otherwise rely on registrar lock + CAA + MFA                                   |

### 16.4 Suggested next research steps

1. ~~Inventory the existing AWS footprint~~: none exists (greenfield).
2. Confirm the CNI on the live cluster (§2).
3. Restructure the doc H-first (G1).
4. Confirm the open console-only items: account plan, Free-plan WAF managed rules and wildcard
   aliases, Tailscale Personal features, SSM/STS on IPv6-only.

## 17. Identity and access provisioning (least privilege)

Scope: every human, CI, workload and AI-agent/MCP identity the design needs across AWS, Tailscale
and Kubernetes. Research only: nothing here is created.

### 17.1 Principles

1. **No long-lived secrets where federation exists.** GitHub OIDC for CI; MFA-gated role sessions for
   humans and the agent; Tailscale workload identity federation for the relay; IAM access keys only for
   cert-manager, until IAM Roles Anywhere replaces them.
2. **One identity per actor.** The AI agent never borrows the owner's identity, so CloudTrail,
   Tailscale audit logs and k8s audit can tell them apart.
3. **Read by default, write through code review.** The agent and the plan role are read-only. Changes
   go through a Terraform PR and an Environment-gated `terraformer apply`. This matches the existing
   lab MCP pattern (`papita-proxmox-lab/mcp/*`: read-only tools, writes gated by plan → approval →
   `confirm=true`, scoped API tokens).
4. **"Read-only" must not include data or secrets.** Explicitly deny state objects, parameters,
   secrets, decryption, Cognito user data, log contents and EC2 user data. A permissions boundary
   only caps permissions, and an implicit deny in it doesn't stop a same-account resource policy
   that names the session ARN
   ([docs](https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_boundaries.html)).
5. **Short sessions.** 1 h default role session duration
   ([roles](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_roles_update-role-settings.html)).
6. **Never pair write access with untrusted input in one agent session.** WAF samples, logs, DNS
   records and resource tags can carry attacker-controlled text (prompt injection). A read-only
   identity bounds the blast radius.

### 17.2 AWS account structure: single standalone account (owner decision)

AWS Organizations and IAM Identity Center are **not used for now**. Everything lives in one
standalone account. Humans and the agent authenticate with **one IAM user (the owner) plus
MFA-gated role assumption**.

- **Owner IAM user `papita-owner`.**
  - Console: password + MFA.
  - Its own policy grants **only** self-service MFA/password/key management and `sts:AssumeRole`
    into `papita-admin`, `papita-viewer` and `papita-agent-ro`. A leaked access key alone can do
    nothing.
  - CLI: **`aws login`** (console-credential sign-in, AWS CLI ≥ 2.32.0). **No access keys exist**
    for this user (its policy denies `iam:CreateAccessKey` on itself). See §17.9 for the decision
    and §17.10 for how agent sessions get their source identity.
- **Every role trust policy:**
  - Principal = `papita-owner` only.
  - MFA: the owner has a registered MFA device (passkey or TOTP), so **every console sign-in, and
    therefore every `aws login`, requires MFA**. Whether `aws login` credentials carry
    `aws:MultiFactorAuthPresent` is **not documented**, so trust policies must not depend on that
    key until it is tested (§17.9).
  - **Role chaining denied:** none of the human/agent roles may call `sts:AssumeRole`.
- **Guardrails without SCPs** (SCPs need an Organization):
  - the `papita-boundary` permissions boundary on every `papita-*` role and user
  - explicit denies in each role:
    - non-`us-east-2` regions (global services and `us-east-1` ACM excepted)
    - `cloudtrail:StopLogging`/`DeleteTrail`
    - `s3:PutAccountPublicAccessBlock`
    - `iam:CreateUser`/`CreateAccessKey` except on `papita-certmanager`
    - `organizations:*`, `account:*`
  - account-level S3 Block Public Access on; IAM account password policy; CloudTrail with log-file
    validation
- **Root:** hardware MFA, no access keys, alternate contacts set. Used only for root-only tasks.
- **Later:** if a second account is ever needed, move to Organizations + Identity Center. The roles
  below map one-to-one to permission sets.

### 17.3 AWS identity inventory

| Identity              | Type / auth                                                                                                             | Used by                                                      | Allow (summary)                                                                                                                                                                                                                                                         | Explicit deny / conditions                                                                                                                                                                                                                                                                                                      | Session / rotation                                                        | Provisioned in                        |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------ | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------- | ------------------------------------- |
| Root                  | root + hardware MFA                                                                                                     | root-only tasks / break-glass                                | everything                                                                                                                                                                                                                                                              | no access keys; alternate contacts set                                                                                                                                                                                                                                                                                          | n/a                                                                       | manual                                |
| `papita-owner`        | IAM user: console password + MFA; CLI via `aws login` (no access keys)                                                  | owner                                                        | self-manage own MFA/password; `signin:AuthorizeOAuth2Access` + `signin:CreateOAuth2Token` on the **same-device** (`…/oauth2/public-client/localhost`) resource only; `sts:AssumeRole` (+ `sts:SetSourceIdentity`) on `papita-admin`, `papita-viewer`, `papita-agent-ro` | deny `iam:CreateAccessKey` on self; deny the `…/remote` cross-device login resource; no direct service access                                                                                                                                                                                                                   | `aws login` session ≤ 12 h; `aws logout` at the end of work               | manual (Phase 0)                      |
| `papita-admin`        | IAM role (`AdministratorAccess`), assumed by `papita-owner` with MFA                                                    | owner: bootstrap and break-glass                             | all                                                                                                                                                                                                                                                                     | trust: principal `papita-owner`; `aws:MultiFactorAuthPresent = true`, `aws:MultiFactorAuthAge < 3600`; `StringNotEqualsIfExists sts:SourceIdentity = papita-agent` (console **Switch role** sets no source identity, so it must stay allowed; an agent-labelled session is rejected)                                            | 1 h                                                                       | manual (§18, step B4)                 |
| `papita-viewer`       | IAM role, assumed by `papita-owner` with MFA                                                                            | owner, daily                                                 | `ViewOnlyAccess` + specific Get/Describe for CloudFront, WAF, ACM, Route 53, Cognito pool config                                                                                                                                                                        | the §17.4 deny list                                                                                                                                                                                                                                                                                                             | 4 h                                                                       | `aws-bootstrap`                       |
| `papita-agent-ro`     | IAM role, assumed from the owner's `aws login` session via the §17.10 helper; **no IAM user and no keys for the agent** | AI agent / MCP                                               | same as `papita-viewer`                                                                                                                                                                                                                                                 | trust requires **`aws:MultiFactorAuthPresent = true` and `aws:MultiFactorAuthAge ≤ 3600` (mandatory, owner decision 2026-10-17)**, plus `sts:SetSourceIdentity` with `sts:SourceIdentity = papita-agent` and `sts:RoleSessionName = papita-agent`; §17.4 deny list; deny any non-read action when `aws:ViaAWSMCPService = true` | **1 h**; each session starts with the owner entering a TOTP code (§17.12) | `aws-bootstrap`                       |
| GitHub OIDC provider  | `token.actions.githubusercontent.com`, `aud = sts.amazonaws.com`, no thumbprint needed                                  | CI                                                           | —                                                                                                                                                                                                                                                                       | —                                                                                                                                                                                                                                                                                                                               | —                                                                         | `aws-bootstrap`                       |
| `papita-tf-plan`      | IAM role, OIDC                                                                                                          | PR plans for `stacks/aws-*`                                  | read of managed services; state `s3:GetObject` on `aws/*` keys; Put/Delete on `aws/*.tflock`                                                                                                                                                                            | `sub` = `repo:Elmorralito/papita-terraform-proxmox-lab:pull_request` (and the immutable `repo:OWNER@ID/REPO@ID:…` form); deny all writes outside the lock files                                                                                                                                                                 | 1 h                                                                       | `aws-bootstrap`                       |
| `papita-tf-apply-aws` | IAM role, OIDC                                                                                                          | `terraformer apply` for `stacks/aws-edge`                    | write to Route 53 zone, CloudFront distribution, WAF ACL, ACM, Cognito pool, EC2/VPC tagged `papita:stack=aws-edge`, `iam:PassRole` **only** for `papita-relay`, state Put on `aws/*`                                                                                   | `sub` = `…:environment:papita-lab-aws` only; permissions boundary `papita-boundary`; `iam:CreateServiceLinkedRole` only with `iam:AWSServiceName` in an allow-list                                                                                                                                                              | 1 h                                                                       | `aws-bootstrap`                       |
| `papita-tf-state-lab` | IAM role, OIDC                                                                                                          | Proxmox/k8s stacks on the lab runner (G9)                    | S3 Get/Put on `proxmox-lab/*`, `clients/*` + their `.tflock`; `ListBucket` with an `s3:prefix` condition                                                                                                                                                                | deny `aws/*` keys (hold the Cognito secret); no other service                                                                                                                                                                                                                                                                   | 1 h                                                                       | `aws-bootstrap`                       |
| `papita-tf-bootstrap` | none: `aws-bootstrap` is applied by the owner with `papita-admin`                                                       | —                                                            | —                                                                                                                                                                                                                                                                       | —                                                                                                                                                                                                                                                                                                                               | —                                                                         | —                                     |
| `papita-relay`        | EC2 instance role                                                                                                       | relay                                                        | **custom** Session Manager minimum: `ssm:UpdateInstanceInformation` + `ssmmessages:{Create,Open}{Control,Data}Channel`; `sts:GetWebIdentityToken` (Tailscale WIF); fallback only: `ssm:GetParameter`/`DeleteParameter` on `/papita/relay/ts-authkey`                    | **not** `AmazonSSMManagedInstanceCore`, which grants `ssm:GetParameter(s)` on `*` ([policy](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/AmazonSSMManagedInstanceCore.html)); IMDSv2, hop limit 1                                                                                                            | instance credentials auto-rotate                                          | `aws-edge`                            |
| `papita-certmanager`  | IAM user + access key (out-of-band), later Roles Anywhere                                                               | cert-manager DNS-01                                          | `route53:GetChange` on `change/*`; `ChangeResourceRecordSets`/`ListResourceRecordSets` on the zone                                                                                                                                                                      | `ChangeResourceRecordSetsRecordTypes = TXT`, `…NormalizedRecordNames = _acme-challenge.example.com`                                                                                                                                                                                                                             | rotate ≤ 90 d                                                             | `aws-edge` (user/policy); key by hand |
| `papita-boundary`     | managed policy, permissions boundary                                                                                    | attached to every `papita-*` role/user except `papita-admin` | caps all to the services in this doc                                                                                                                                                                                                                                    | deny `iam:*` outside `role/papita-*`/`user/papita-*`, deny `organizations:*`, `account:*`, billing, `ce:*`, `cloudtrail:Stop*/Delete*`; region deny (stands in for SCPs)                                                                                                                                                        | —                                                                         | `aws-bootstrap`                       |
| Service-linked roles  | AWS-created                                                                                                             | CloudFront, EC2 Spot/recovery, SSM                           | AWS-defined                                                                                                                                                                                                                                                             | creation only through the allow-listed `iam:CreateServiceLinkedRole`                                                                                                                                                                                                                                                            | —                                                                         | automatic                             |

Not needed: **Cognito** with TOTP MFA has no SNS/SMS role; **DDNS** user is dropped under H; **no
DynamoDB** lock table (S3 `use_lockfile`).

### 17.4 Deny list for human-viewer and agent read-only sets

`ViewOnlyAccess` is the base. Unlike `ReadOnlyAccess` it excludes `s3:GetObject`, `ssm:Get*`,
`logs:Get*` and `cognito-idp:AdminGet*`, but it still allows `cognito-idp:ListUsers`
([ViewOnlyAccess](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/ViewOnlyAccess.html),
[ReadOnlyAccess](https://docs.aws.amazon.com/aws-managed-policy/latest/reference/ReadOnlyAccess.html)).
`ReadOnlyAccess` must **not** be used: it can read state files, parameters (SecureStrings under
`aws/ssm` included, inferred) and log contents.

Explicit `Deny`:

| Action(s)                                                                                      | Why                                                                                   |
| ---------------------------------------------------------------------------------------------- | ------------------------------------------------------------------------------------- |
| `s3:GetObject*` on `arn:aws:s3:::papita-tfstate-*/*`                                           | state holds secrets                                                                   |
| `ssm:GetParameter*`, `secretsmanager:GetSecretValue`, `kms:Decrypt`                            | secrets                                                                               |
| `cognito-idp:ListUsers*`, `AdminGetUser`, `AdminListGroupsForUser`                             | user personal data                                                                    |
| `logs:GetLogEvents`, `FilterLogEvents`, `StartQuery`, `GetQueryResults`, `StartLiveTail`       | log contents may hold personal data/tokens                                            |
| `ec2:DescribeInstanceAttribute`, `GetConsoleOutput`, `GetConsoleScreenshot`, `GetPasswordData` | user data / console may leak bootstrap secrets                                        |
| `ssm:StartSession`, `ssm:SendCommand`                                                          | no shell for read-only identities                                                     |
| `sts:AssumeRole*`, `iam:PassRole`, `iam:Create*`, `Put*`, `Attach*`, `Update*`                 | no escalation                                                                         |
| `ce:*`                                                                                         | Cost Explorer is not used (owner decision); spend is watched with Budgets emails only |
| `wafv2:GetSampledRequests` (agent only)                                                        | attacker-controlled content, a prompt-injection vector; allowed for the human viewer  |

Add specific reads that `ViewOnlyAccess` lacks: `cloudfront:GetDistribution*`,
`wafv2:GetWebACL`, `acm:DescribeCertificate`, `route53:ListResourceRecordSets`,
`cognito-idp:DescribeUserPool*`. `SecurityAudit` is an alternative base that already includes
some of these.

### 17.5 AI agent / MCP configuration

| Surface                               | Recommended server                                                                                                                                                                                                           | Identity                                                                         | Least-privilege settings                                                                                                                                                                                                                                                                                                                                       |
| ------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------------------------------------------------------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| AWS                                   | **Remote AWS MCP Server** (GA 2026-05-06, `https://aws-mcp.us-east-1.api.aws/mcp`: the MCP service endpoint, not a resource Region; profile and resources stay `us-east-2`; no extra charge) via `mcp-proxy-for-aws` (SigV4) | profile `papita-agent-ro` → role `papita-agent-ro`                               | proxy `--read-only`; version-pinned `mcp-proxy-for-aws-cli`. IAM conditions `aws:ViaAWSMCPService` / `aws:CalledViaAWSMCP` let policy deny writes made through MCP. The old `aws-mcp:*` actions **no longer have effect**, so don't rely on them ([IAM](https://docs.aws.amazon.com/agent-toolkit/latest/userguide/security_iam_service-with-iam.html))        |
| AWS (self-hosted alt.)                | `awslabs.aws-api-mcp-server`                                                                                                                                                                                                 | `AWS_API_MCP_PROFILE_NAME=papita-agent-ro`                                       | `READ_OPERATIONS_ONLY=true`, `REQUIRE_MUTATION_CONSENT=true`, `denyList` in `~/.aws/aws-api-mcp/mcp-security-policy.json` (exact strings, no wildcards). Its README says IAM remains the primary control and that read-only roles can still expose credentials in output ([README](https://github.com/awslabs/mcp/blob/main/src/aws-api-mcp-server/README.md)) |
| AWS docs                              | AWS Knowledge MCP                                                                                                                                                                                                            | none (no credentials)                                                            | safe to enable freely                                                                                                                                                                                                                                                                                                                                          |
| AWS cost                              | **avoid** `billing-cost-management-mcp-server`                                                                                                                                                                               | —                                                                                | its documented permissions include writes (`s3:PutObject`, Athena, Storage Lens)                                                                                                                                                                                                                                                                               |
| Tailscale                             | **no official tailnet-management MCP**; third-party servers only                                                                                                                                                             | OAuth client `agent-ro`                                                          | scopes `devices:core:read`, `devices:routes:read`, `policy_file:read`, `dns:read`, `logs:configuration:read`; tokens last 1 h. Prefer a thin wrapper or the CLI over an unvetted third-party MCP. **Never** an admin API key; replace the `TAILSCALE_API_KEY` fallback in `pfsense-mcp` with this client                                                       |
| Kubernetes                            | `containers/kubernetes-mcp-server` (most prominent; not an official k8s project)                                                                                                                                             | ServiceAccount `agent-readonly`, token from `kubectl create token --duration=1h` | `read_only = true`, `disable_destructive = true`, plus `[[denied_resources]] kind = "Secret"` (Secrets aren't blocked by default). Bind the built-in `view` ClusterRole (excludes Secrets) plus an aggregated read role for Gateway API, Envoy Gateway, cert-manager and Tailscale CRDs                                                                        |
| Proxmox / pfSense / OpenWrt / TrueNAS | existing lab MCPs                                                                                                                                                                                                            | existing scoped tokens                                                           | unchanged; already read-by-default with gated writes                                                                                                                                                                                                                                                                                                           |

How the agent makes changes: it **opens a PR** (Terraform, tailnet policy file, manifests). The
owner reviews it, and `terraformer apply` runs under `papita-tf-apply-aws` behind the
`papita-lab-aws` Environment. No write role is available to the agent. If a narrow
operational write is ever needed (e.g. `ec2:RebootInstances` on the relay,
`cloudfront:CreateInvalidation`), create a separate `papita-agent-ops` role with only
those actions on those ARNs. Its trust policy is enabled on demand and removed afterwards.

Credential handling:

- MCP configs reference **profile names only**. No keys go in `.env`, MCP JSON or prompts.
- Base: `aws login --profile papita-owner` (browser sign-in with MFA). Credentials are cached under
  `~/.aws/login/cache` and refresh every 15 min, for up to 12 h.
- The agent profile `papita-agent-ro` uses the `credential_process` helper (§17.10) that assumes
  `papita-agent-ro` with `SourceIdentity=papita-agent`. Any SDK/MCP server can use it, including
  ones without native `aws login` support.

### 17.6 Tailscale identity inventory

| Identity         | Credential                                                                                   | Scopes / tags                                                                                               | Used by                        | Notes                                            |
| ---------------- | -------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- | ------------------------------ | ------------------------------------------------ |
| Owner / admins   | SSO login with MFA                                                                           | admin role                                                                                                  | humans                         | maintenance channel                              |
| `k8s-operator`   | OAuth client (WIF when GA for the operator)                                                  | write `devices:core`, `auth_keys`, `services`; tag `tag:k8s-operator` owning `tag:k8s`, `tag:k8s-public-gw` | Tailscale k8s operator         | Secret in `tailscale` namespace                  |
| `aws-edge-relay` | WIF, custom issuer = AWS IAM outbound identity federation; subject = `papita-relay` role ARN | `auth_keys` (to join), tag `tag:aws-edge`                                                                   | relay                          | fallback: one-off pre-approved tagged key (T4)   |
| `policy-gitops`  | OAuth client or WIF from GitHub (`tailscale/gitops-acl-action`)                              | `policy_file` (+ its required `devices:core:read`, `devices:posture_attributes:read`)                       | CI on `main` in an Environment | the policy file and its `tests` live in git (O8) |
| `agent-ro`       | OAuth client                                                                                 | read-only scopes (§17.5)                                                                                    | AI agent                       | 1 h tokens                                       |

#### Scope and tag design (resolves the docs conflict)

Tailscale's docs disagree on whether `auth_keys` or `devices:core` requires tags
([trust credentials](https://tailscale.com/docs/reference/trust-credentials),
[OAuth clients](https://tailscale.com/kb/1215/oauth-clients)). The design below is correct under
**either** reading:

1. **Every credential with any write scope carries exactly one dedicated tag**, owned by
   `autogroup:admin` (or by the operator tag for its children). A tag on a credential only
   **limits** which tags its keys/devices may get. If tags are required, the rule satisfies it; if
   not, it costs nothing.
2. **Credential tags that never appear on a device** (e.g. `tag:ci-policy`) are used in **no** grant,
   so they confer no network access.
3. **Read-only credentials get no tag and no write scope.**
4. **Prefer federation over secrets:**
   - GitHub → Tailscale WIF for policy GitOps
   - AWS outbound identity → Tailscale WIF for the relay
   - an OAuth secret only for the k8s operator (until its WIF support leaves beta) and the local
     agent (no OIDC issuer). Rotate those secrets ≤ 90 days.

| Credential       | Kind                                                                                                              | Scopes                                                                                                | Credential tag                | Device tags it can create                                       |
| ---------------- | ----------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------- | ----------------------------- | --------------------------------------------------------------- |
| `k8s-operator`   | OAuth client (→ WIF later)                                                                                        | `devices:core`, `auth_keys`, `services`                                                               | `tag:k8s-operator`            | `tag:k8s`, `tag:k8s-public-gw` (tagOwners = `tag:k8s-operator`) |
| `aws-edge-relay` | WIF (custom issuer = AWS outbound federation, subject = `papita-relay` role ARN)                                  | `auth_keys`                                                                                           | `tag:aws-edge`                | `tag:aws-edge` only                                             |
| `policy-gitops`  | WIF (GitHub OIDC, subject pinned to `repo:Elmorralito/papita-terraform-proxmox-lab:environment:tailscale-policy`) | `policy_file`, `devices:core:read`, `devices:posture_attributes:read`                                 | `tag:ci-policy` (in no grant) | none                                                            |
| `agent-ro`       | OAuth client                                                                                                      | `devices:core:read`, `devices:routes:read`, `policy_file:read`, `dns:read`, `logs:configuration:read` | none                          | none                                                            |

`policy_file` write is effectively admin over the network. It is used only from `main`, behind a
GitHub Environment with the owner as required reviewer, and every change must pass the policy
`tests`.

#### Policy skeleton (HuJSON, illustrative)

```jsonc
{
  "tagOwners": {
    "tag:k8s-operator": ["autogroup:admin"],
    "tag:k8s": ["tag:k8s-operator"],
    "tag:k8s-public-gw": ["tag:k8s-operator"],
    "tag:aws-edge": ["autogroup:admin"],
    "tag:ci-policy": ["autogroup:admin"],
  },
  "grants": [
    // Service channel: relay -> public Gateway proxy, one port, nothing else.
    {
      "src": ["tag:aws-edge"],
      "dst": ["tag:k8s-public-gw"],
      "ip": ["tcp:443"],
    },
    // Maintenance grants (admins -> lab hosts) stay as narrowed per T2.
  ],
  "autoApprovers": { "routes": {} }, // Tier 2 CIDRs added only when needed
  "tests": [/* full set in §17.11 */],
}
```

The complete `tests` and `sshTests` blocks are in §17.11.

### 17.7 Kubernetes identity inventory

| ServiceAccount                                  | Namespace            | Role                                  | Notes                                                                       |
| ----------------------------------------------- | -------------------- | ------------------------------------- | --------------------------------------------------------------------------- |
| `agent-readonly`                                | `agent-access`       | `view` + aggregated CRD read          | no Secrets; short-lived tokens; reachable only over the maintenance channel |
| `github-deploy-piggies`                         | `piggies-vetpharma`  | existing namespace-scoped deploy RBAC | unchanged (`addons/helm-deploy/rbac-piggies.yaml`)                          |
| cert-manager, Envoy Gateway, Tailscale operator | their own namespaces | chart-provided                        | review chart RBAC at pin time; no cluster-admin                             |

### 17.8 Verification and drift

- **Policy trim from CloudTrail:** after 30–60 days, compare actions actually used in CloudTrail with the CI and agent policies and remove unused actions. IAM Access Analyzer policy generation is out of scope (2026-10-19).
- **Policy tests in CI:** use the IAM Policy Simulator to
  assert that `papita-agent-ro` is denied `s3:GetObject` on state and `ssm:GetParameter`, plus
  Tailscale policy `tests` for tag isolation. Access Analyzer custom checks are out of scope.
- **Attribution:** the agent's sessions use a distinct role (`papita-agent-ro`), the session name
  `papita-agent`, and a mandatory `sourceIdentity=papita-agent` that persists through the session ([docs](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_temp_control-access_monitor.html)).
- **MFA:** enforced at console sign-in, which every `aws login` goes through. MFA condition keys
  are added to the trust policies only after the §17.9 test proves `aws login` sessions carry them.
  CI uses OIDC, where MFA keys don't exist; its protection is the `sub` pinning + the GitHub
  Environment reviewer.
- **GitHub OIDC subject change:** repos created, renamed or transferred after 2026-07-15 use the
  immutable `repo:OWNER@ID/REPO@ID:…` subject. Trust both forms until you opt in
  ([changelog](https://github.blog/changelog/2026-04-23-immutable-subject-claims-for-github-actions-oidc-tokens/)).
- **Budget impact: $0.** IAM, STS, OIDC, Session Manager and Tailscale WIF/OAuth are free. Cost
  Explorer is not enabled.

### 17.9 Agent AWS access: should it use `aws login`? (owner question, 2026-10-17)

**Answer: yes.** Base the agent's AWS access on the owner's `aws login` session instead of a stored
access key, with the adjustments below.

`aws login` was launched 2025-11-19 (AWS CLI ≥ 2.32.0). It supports root, IAM users and IAM
federation, but **not** Identity Center. It uses OAuth 2.0 authorization code + PKCE through the
browser. Credentials last 15 min and auto-refresh for up to 12 h; the cache is `~/.aws/login/cache`
and the profile key is `login_session`. It is controlled by `signin:AuthorizeOAuth2Access` and
`signin:CreateOAuth2Token` (managed policy `SignInLocalDevelopmentAccess`), with separate resources
for same-device and `--remote` logins. AWS presents it as "a secure alternative to long-term static
access keys".

Sources: [what's new](https://aws.amazon.com/about-aws/whats-new/2025/11/console-credentials-aws-cli-sdk-authentication/),
[blog](https://aws.amazon.com/blogs/security/simplified-developer-access-to-aws-with-aws-login/),
[CLI guide](https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-sign-in.html),
[SDK guide](https://docs.aws.amazon.com/sdkref/latest/guide/feature-login-credentials.html).

| Option for the agent's AWS credentials                                | Long-lived secret           | Human gate                                       | Attribution                          | Verdict         |
| --------------------------------------------------------------------- | --------------------------- | ------------------------------------------------ | ------------------------------------ | --------------- |
| Dedicated IAM user + access key for the agent                         | **yes** (agent holds it)    | none                                             | user name                            | ✗ rejected      |
| Owner access key + `mfa_serial` → `papita-agent-ro` (previous design) | **yes** (owner key on disk) | TOTP each role session (≤ 1 h)                   | role + source identity               | ✗ superseded    |
| IAM Roles Anywhere certificate on the workstation                     | yes (private key on disk)   | none                                             | cert subject                         | ✗ no human gate |
| **`aws login` (owner, MFA at sign-in) → helper → `papita-agent-ro`**  | **none**                    | browser sign-in with MFA, once per ≤ 12 h window | role + `sourceIdentity=papita-agent` | **✓ chosen**    |

Adjustments and caveats:

1. **No access keys at all.** The owner user denies `iam:CreateAccessKey` on itself, so the only way
   to get owner credentials is console sign-in with MFA.
2. **The MFA flag is mandatory for the agent role** (owner decision, 2026-10-17). Because AWS
   doesn't document whether `aws login` sessions carry `aws:MultiFactorAuthPresent` (the blog's
   sample CloudTrail shows `"mfaAuthenticated": "false"`), the design doesn't rely on it. The
   helper passes a TOTP code **directly to STS** on every agent AssumeRole (§17.12).
3. **Human gate per hour, not per 12 h.** Because each agent session needs a fresh TOTP code
   (§17.12), the 12 h `aws login` window alone can't mint agent sessions. Still run `aws logout` at
   the end of work.
4. **Same-device only.** Deny the `…:oauth2/public-client/remote` resource, so the cross-device
   code-paste flow (phishable) can't be used.
5. **Tooling support:**
   - boto3/botocore support the login provider from botocore **1.41.0** with `botocore[crt]`; JS v3,
     Java 2.x, .NET and Rust support it; Go v2 does **not**.
   - The §17.10 `credential_process` helper avoids depending on each MCP server's SDK version.
   - AWS's own fallback is `credential_process = aws configure export-credentials --profile <login-profile> --format process`.
6. **Admin work:** use the console **Switch role** into `papita-admin`, and **CloudShell** for admin
   CLI tasks such as applying `aws-bootstrap`. That avoids needing MFA-context assumptions on the
   CLI for the most privileged role.

### 17.10 Agent source identity (follow-up to §17.9)

**Question:** how do agent sessions get `sourceIdentity=papita-agent` when the AWS CLI/SDK shared
config has no `source_identity` setting?

**Answer:** use a small `credential_process` helper. The assume-role profile settings are only
`credential_source`, `duration_seconds`, `external_id`, `mfa_serial`, `role_arn`,
`role_session_name`, `source_profile` and `web_identity_token_file`
([docs](https://docs.aws.amazon.com/sdkref/latest/guide/feature-assume-role-credentials.html)).
`SourceIdentity` can only be set on the AssumeRole call itself
([docs](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_temp_control-access_monitor.html)).

Design:

- **`~/.aws/config`:**
  - `[profile papita-owner]` → `login_session = arn:aws:iam::<acct>:user/papita-owner`, `region = us-east-2` (on the Free plan the human profile is the `aws login` session for `AccountFullAccessRole`; Amendment A)
  - `[profile papita-agent-ro]` → `credential_process = <path>/papita-agent-creds`, `region = us-east-2`
- **The helper has two commands**, because `credential_process` runs without a terminal and can't
  ask for a TOTP code:
  1. **`papita-agent-session start`**, run by the owner in a terminal:
     - opens a session with `profile_name="papita-owner"` (the `aws login` cache)
     - prompts for the TOTP code
     - calls `sts:AssumeRole` with `RoleArn=…/papita-agent-ro`, `RoleSessionName=papita-agent`,
       `SourceIdentity=papita-agent`, `SerialNumber=arn:aws:iam::<acct>:mfa/papita-owner-totp`,
       `TokenCode=<code>` and `DurationSeconds=3600`
     - stores the resulting 1 h credentials in the **OS keychain** (not a file)
  2. **`papita-agent-creds`**, the `credential_process` target:
     - returns the keychain credentials as `credential_process` JSON while they're valid
     - after expiry, exits non-zero with no output, so the agent loses access until the owner runs
       `start` again
     - never logs credentials
- **`papita-agent-session stop`** deletes the keychain entry early.
- **`papita-agent-ro` trust policy:**
  - Principal `arn:aws:iam::<acct>:user/papita-owner`
  - Actions `sts:AssumeRole` + `sts:SetSourceIdentity`
  - `Bool`: `aws:MultiFactorAuthPresent = true`; `NumericLessThan`: `aws:MultiFactorAuthAge < 3600`
  - `StringEquals`: `sts:SourceIdentity = papita-agent` and `sts:RoleSessionName = papita-agent`
- **`papita-viewer` / `papita-admin` trust:** principal `papita-owner` + MFA conditions +
  `StringNotEqualsIfExists sts:SourceIdentity = papita-agent`. The console **Switch role** sets no
  source identity, so requiring `papita-owner` would lock it out. An agent-labelled session is
  rejected, and source identity can't be changed within a session.
- **Rules for the value:** 2–256 characters, no `aws:` prefix. It persists through role chaining and
  appears as `userIdentity.sessionContext.sourceIdentity` in CloudTrail.
- **Location:** the helper lives in the owner's dotfiles or a small tool repo, **not** in this repo
  (research scope).

### 17.11 Tailscale policy tests

Tailscale rejects any policy-file change whose `tests`/`sshTests` fail, both in the admin console
and in `tailscale/gitops-acl-action` (`test` on PRs, `apply` on `main`). Tests evaluate grants as
well as ACLs.

Syntax rules ([policy syntax](https://tailscale.com/kb/1337/policy-syntax)):

- `src` is a user, group, tag or host.
- `accept`/`deny` entries are `host:port` with a **single numeric port** (ICMP uses port `0`).
- **No CIDRs or wildcards:** list representative IPs.
- `proto` is optional (omitted means TCP or UDP).

Whether app capabilities and `via` routes are covered by tests is undocumented (**UNVERIFIED**).

The lab IPs below come from `modules/cluster-facts/main.tf` and the k8s-monitor compose file.
`group:admins` and the maintenance tags reflect the **target state** after the T2 narrowing.
Adjust names to the real tailnet.

```jsonc
{
  "hosts": {
    "openwrt": "172.16.0.1",
    "minio-qdev": "172.16.0.99",
    "truenas": "172.16.0.100",
    "pve-001": "172.16.0.101",
    "pve-002": "172.16.0.102",
    "pve-003": "172.16.0.103",
    "pve-004": "172.16.0.104",
    "pg-misc-core": "172.16.20.10",
    "monitor": "172.16.20.11",
    "k8s-api-vip": "172.16.30.10",
    "k8s-cp-01": "172.16.30.21",
    "k8s-worker-01": "172.16.30.31",
    "ingress-lan": "172.16.30.50",
  },

  "tests": [
    // 1. Service channel: the relay reaches ONLY the public Gateway proxy on 443.
    {
      "src": "tag:aws-edge",
      "proto": "tcp",
      "accept": ["tag:k8s-public-gw:443"],
      "deny": [
        "tag:k8s-public-gw:80",
        "tag:k8s-public-gw:22",
        "tag:k8s:443",
        "tag:k8s-operator:443",
        "pve-001:8006",
        "pve-002:22",
        "pve-003:8006",
        "pve-004:22",
        "minio-qdev:9000",
        "truenas:443",
        "openwrt:22",
        "openwrt:443",
        "k8s-api-vip:6443",
        "k8s-cp-01:6443",
        "k8s-worker-01:10250",
        "ingress-lan:443",
        "pg-misc-core:5432",
        "monitor:3000",
        "monitor:9090",
        "monitor:9093",
        "tag:private-node:22",
        "tag:pve-oldtimers-cluster:22",
      ],
    },
    // 2. The public Gateway proxy never initiates into the lab or back to AWS.
    {
      "src": "tag:k8s-public-gw",
      "deny": [
        "tag:aws-edge:443",
        "tag:aws-edge:22",
        "pve-001:8006",
        "minio-qdev:9000",
        "k8s-api-vip:6443",
        "pg-misc-core:5432",
        "openwrt:22",
      ],
    },
    // 3. Other operator-created proxies stay out of the maintenance plane.
    {
      "src": "tag:k8s",
      "deny": [
        "pve-001:8006",
        "pve-001:22",
        "minio-qdev:9000",
        "truenas:443",
        "k8s-api-vip:6443",
        "tag:aws-edge:443",
      ],
    },
    // 4. Maintenance channel: admins keep the access they need...
    {
      "src": "group:admins",
      "proto": "tcp",
      "accept": [
        "pve-001:8006",
        "pve-001:22",
        "k8s-api-vip:6443",
        "monitor:3000",
        "openwrt:443",
      ],
      // ...but have no network path to the service-channel relay (managed via SSM, §13.7).
      "deny": ["tag:aws-edge:22", "tag:aws-edge:443"],
    },
    // 5. Narrowed admin-device tags (T2): only the documented host/ports.
    {
      "src": "tag:private-node",
      "proto": "tcp",
      "accept": ["pve-001:8006", "pve-001:22"],
      "deny": [
        "pve-002:22",
        "minio-qdev:9000",
        "truenas:443",
        "pg-misc-core:5432",
        "tag:aws-edge:443",
      ],
    },
    // 6. Untagged/unknown members get nothing in the lab.
    {
      "src": "autogroup:member",
      "deny": [
        "pve-001:8006",
        "minio-qdev:9000",
        "k8s-api-vip:6443",
        "tag:k8s-public-gw:443",
        "tag:aws-edge:443",
      ],
    },
  ],

  "sshTests": [
    // Nobody gets Tailscale SSH to the relay (SSM only).
    {
      "src": "group:admins",
      "dst": ["tag:aws-edge"],
      "deny": ["root", "ec2-user"],
    },
    // Service-channel tags can never SSH into hypervisors or proxies.
    {
      "src": "tag:aws-edge",
      "dst": ["tag:pve-oldtimers-cluster", "tag:k8s-public-gw"],
      "deny": ["root"],
    },
    {
      "src": "tag:k8s-public-gw",
      "dst": ["tag:pve-oldtimers-cluster"],
      "deny": ["root"],
    },
    // Admins reach PVE nodes over Tailscale SSH only in check mode (re-auth), never silently.
    {
      "src": "group:admins",
      "dst": ["tag:pve-oldtimers-cluster"],
      "check": ["root"],
    },
  ],
}
```

Notes:

- **Test 6 needs a check.** `autogroup:member` as a test `src` is valid per the syntax ("group"),
  but confirm `autogroup:*` is accepted in `tests`; if not, use a dedicated test user.
- **`check` sshTests require matching `ssh` rules with `"action": "check"`.** The PVE nodes
  currently run `tailscale up --ssh` (`setup-pve-node.usage.txt:76`), so these tests will fail
  until the SSH rules are tightened. That's intended: it forces the T2/G4 change.
- **Placement:** keep the policy file and tests in git, with `test` on every PR and `apply` from
  `main` behind the `tailscale-policy` Environment (§17.6). A failing test blocks the change
  before it reaches the tailnet.

### 17.12 Mandatory MFA for agent sessions (owner decision, 2026-10-17)

**Requirement:** every AWS session the agent uses must carry the MFA flag
(`aws:MultiFactorAuthPresent = true`), enforced by the `papita-agent-ro` trust policy.

**The agent has no IAM user.** A dedicated agent user would need its own access key, and MFA for it
would still require a human to type the code: giving the agent the TOTP seed defeats MFA. So
"MFA for the agent" is enforced on the agent **role sessions**, started by the owner.

**How the flag is guaranteed:** the owner passes `SerialNumber` + `TokenCode` to `sts:AssumeRole`
(§17.10 `start`). This is the documented way to put MFA context on an assumed-role session. It
doesn't depend on whether `aws login` credentials carry MFA context.

Requirements:

1. **Register a virtual TOTP MFA device** on `papita-owner` (e.g. `papita-owner-totp`). Passkeys and
   security keys **can't be passed to STS**: "You cannot pass the MFA information for a security
   key or passkey to AWS STS API operations"
   ([IAM MFA](https://docs.aws.amazon.com/IAM/latest/UserGuide/id_credentials_mfa.html)). IAM users
   can hold several MFA devices, so a passkey can stay for console sign-in.
2. **Trust conditions:** `aws:MultiFactorAuthPresent = true`, `aws:MultiFactorAuthAge < 3600`,
   `sts:SourceIdentity = papita-agent` and `sts:RoleSessionName = papita-agent`.
3. **Owner's permissions** allow `sts:AssumeRole` + `sts:SetSourceIdentity` on `papita-agent-ro`. A
   `Deny` with `BoolIfExists aws:MultiFactorAuthPresent = false` on that action is a second guard.

**One unverified dependency:** whether credentials from `aws login` may call `AssumeRole` **with**
`SerialNumber`/`TokenCode`. It isn't documented either way. Verify with three commands before
building:

| Test | Command (after `aws login --profile papita-owner`)                                                                                                     | Pass means                                                                                             |
| ---- | ------------------------------------------------------------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------ |
| T-A  | `aws sts assume-role --profile papita-owner --role-arn <test-role-requiring-MFA> --role-session-name t --source-identity papita-agent` (no MFA params) | `aws login` sessions already carry the MFA flag                                                        |
| T-B  | same, plus `--serial-number arn:aws:iam::<acct>:mfa/papita-owner-totp --token-code <code>`                                                             | the §17.10 design works as written                                                                     |
| T-C  | check the CloudTrail `AssumeRole` event                                                                                                                | `additionalEventData.MFAUsed`/`sessionContext.attributes.mfaAuthenticated = true` on the agent session |

Decision after the tests:

- **T-B passes:** use §17.10 as written. MFA per agent session, hourly human gate, no access keys.
- **Only T-A passes:** the flag is satisfied by the `aws login` sign-in. Keep the `start`
  command anyway, with a local TOTP check, so the hourly gate remains, or accept a 12 h gate.
- **Both fail:** `aws login` credentials can't produce an MFA-flagged role session. Two fallbacks:
  - **Preferred:** start agent sessions from **CloudShell** after a console sign-in with MFA, then
    copy the 1 h credentials into the keychain with `start --from-cloudshell`. Clunky, but no keys.
  - **Last resort:** one owner access key stored only in the OS keychain, whose policy allows
    **nothing** except `sts:AssumeRole` on the three roles with MFA. The key alone is useless
    without the TOTP code. Rotate it ≤ 90 days.

## 18. Manual setup runbook: new AWS account → agent enabled

Everything a **human** must do by hand, in order, on a brand-new AWS account, before the AI agent
can work through `papita-agent-ro`. It follows the decisions in §17:

- single standalone account, no Organizations/Identity Center
- owner IAM user with no access keys, `aws login`
- mandatory MFA on agent sessions
- Cost Explorer not used
- region `us-east-2` (project Region)

Research only: the `aws-bootstrap` stack and the helper referenced below don't exist yet.

Legend: 🔑 root user · 👤 `papita-owner` (console) · 🛡️ `papita-admin` (switched role) ·
💻 owner workstation.

### Phase A: account creation and root hardening (🔑, ~30 min)

| #   | Step                                                                                                              | Notes                                                                                                                   |
| --- | ----------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------- |
| A1  | Sign up with a **dedicated email alias** (e.g. `aws-papita@…`) and a long unique password from a password manager | the root email is the ultimate recovery path; protect that mailbox with MFA too                                         |
| A2  | Choose the **paid account plan** at sign-up (or upgrade immediately)                                              | accounts on the AWS _Free_ plan can't subscribe to CloudFront flat-rate plans (§1). The paid plan has no fee of its own |
| A3  | **Root MFA:** register a passkey/hardware key, plus a second device as backup                                     | store the backup offline                                                                                                |
| A4  | **Never create root access keys**; confirm none exist (IAM → Security credentials)                                |                                                                                                                         |
| A5  | **Alternate contacts** (billing, operations, security) → your email                                               | Account settings                                                                                                        |
| A6  | Enable **"IAM user and role access to Billing information"**                                                      | root-only setting; lets `papita-admin` see bills and Budgets                                                            |
| A7  | Console default region → **us-east-2**                                                                            |                                                                                                                         |
| A8  | **Don't open Cost Explorer**                                                                                      | opening it is what enables it; it's excluded by decision. Budgets works from the Billing console                        |
| A9  | Create IAM user **`papita-owner`**: console access, custom password, **no access keys**, no groups                | the last thing root creates besides A10                                                                                 |
| A10 | Create role **`papita-admin`**: trust policy below, `AdministratorAccess`, max session **1 h**                    | the only admin path from now on                                                                                         |
| A11 | Attach the **owner inline policy** below to `papita-owner`                                                        | allows self-MFA, `aws login` (same device), and assuming the `papita-*` roles. Nothing else                             |
| A12 | **Sign out of root.** Put the credentials + backup MFA in offline storage                                         | root is now break-glass only                                                                                            |

`papita-admin` trust policy (illustrative):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Effect": "Allow",
      "Principal": { "AWS": "arn:aws:iam::<acct>:user/papita-owner" },
      "Action": ["sts:AssumeRole", "sts:SetSourceIdentity"],
      "Condition": {
        "Bool": { "aws:MultiFactorAuthPresent": "true" },
        "NumericLessThan": { "aws:MultiFactorAuthAge": "3600" },
        "StringNotEqualsIfExists": { "sts:SourceIdentity": "papita-agent" }
      }
    }
  ]
}
```

`papita-owner` inline policy (illustrative). Base the MFA statements on AWS's
[self-manage MFA example](https://docs.aws.amazon.com/IAM/latest/UserGuide/reference_policies_examples_iam_mfa-selfmanage.html):

```json
{
  "Version": "2012-10-17",
  "Statement": [
    {
      "Sid": "SelfPasswordAndMfa",
      "Effect": "Allow",
      "Action": [
        "iam:GetUser",
        "iam:ChangePassword",
        "iam:GetLoginProfile",
        "iam:ListMFADevices",
        "iam:EnableMFADevice",
        "iam:ResyncMFADevice",
        "iam:CreateVirtualMFADevice"
      ],
      "Resource": [
        "arn:aws:iam::<acct>:user/papita-owner",
        "arn:aws:iam::<acct>:mfa/*"
      ]
    },
    {
      "Sid": "ConsoleCredentialsForCliSameDeviceOnly",
      "Effect": "Allow",
      "Action": ["signin:AuthorizeOAuth2Access", "signin:CreateOAuth2Token"],
      "Resource": "arn:aws:signin:*:<acct>:oauth2/public-client/localhost"
    },
    {
      "Sid": "AssumePapitaRoles",
      "Effect": "Allow",
      "Action": ["sts:AssumeRole", "sts:SetSourceIdentity"],
      "Resource": [
        "arn:aws:iam::<acct>:role/papita-admin",
        "arn:aws:iam::<acct>:role/papita-viewer",
        "arn:aws:iam::<acct>:role/papita-agent-ro",
        "arn:aws:iam::<acct>:role/papita-mfa-test"
      ]
    },
    {
      "Sid": "NoCrossDeviceLogin",
      "Effect": "Deny",
      "Action": ["signin:AuthorizeOAuth2Access", "signin:CreateOAuth2Token"],
      "Resource": "arn:aws:signin:*:<acct>:oauth2/public-client/remote"
    },
    {
      "Sid": "NoAccessKeys",
      "Effect": "Deny",
      "Action": ["iam:CreateAccessKey", "iam:UpdateAccessKey"],
      "Resource": "arn:aws:iam::<acct>:user/papita-owner"
    },
    {
      "Sid": "NoRoleAssumptionWithoutMfa",
      "Effect": "Deny",
      "Action": "sts:AssumeRole",
      "Resource": "*",
      "Condition": { "BoolIfExists": { "aws:MultiFactorAuthPresent": "false" } }
    }
  ]
}
```

Notes:

- **The last `Deny` is safe** for console Switch role (MFA sign-in) and for the TOTP-based
  AssumeRole (§17.12). It would block plain `aws login` → AssumeRole if those credentials lack MFA
  context. That's intended, since agent sessions must be MFA-flagged.
- **This owner policy stays manual** (not in Terraform). It's the root of trust; a bad apply could
  lock the owner out.

### Phase B: owner sign-in and MFA devices (👤, ~10 min)

| #   | Step                                                                                        | Notes                                                   |
| --- | ------------------------------------------------------------------------------------------- | ------------------------------------------------------- |
| B1  | Sign in as `papita-owner` and change the password if prompted                               | account-alias sign-in URL                               |
| B2  | Register a **passkey** (console sign-in)                                                    | Security credentials → MFA                              |
| B3  | Register a **virtual TOTP device** named **`papita-owner-totp`** in an authenticator app    | **required:** passkeys can't be passed to STS (§17.12)  |
| B4  | Sign out and back in (with MFA), then **Switch role** → `papita-admin` and confirm it works | proves the admin trust policy (MFA via console session) |

### Phase C: account baseline (🛡️ as `papita-admin`, ~20 min)

| #   | Step                                                                                                             | Notes                                                                                                                 |
| --- | ---------------------------------------------------------------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------- |
| C1  | **S3 Block Public Access** at account level: all four on                                                         |                                                                                                                       |
| C2  | **IAM password policy:** ≥ 16 chars, prevent reuse                                                               |                                                                                                                       |
| C3  | **CloudTrail:** one multi-region trail, management events, log-file validation on, to a new private S3 bucket    | first management-events trail is free; storage costs cents                                                            |
| C4  | **IAM Access Analyzer — do not create**                                                                          | Out of scope on the new AWS experience (2026-10-19). The service is unsupported until advanced features are activated |
| C5  | **AWS Budgets:** monthly cost budget **$3**, alerts at 80% actual and 100% forecast → owner email                | the only spend monitor (no Cost Explorer)                                                                             |
| C6  | Create a temporary test role **`papita-mfa-test`**: same trust as `papita-agent-ro` (§17.12), **no permissions** | used only in Phase D, then deleted                                                                                    |

### Phase D: workstation and MFA verification (💻, ~20 min)

| #   | Step                                                                                                                                  | Notes                                           |
| --- | ------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------- |
| D1  | Install AWS CLI **≥ 2.32.0**, Python with **botocore ≥ 1.41.0 + `[crt]`**, Terraform **≥ 1.11**                                       | `aws login` / boto3 login provider requirements |
| D2  | Add `[profile papita-owner]` with `login_session = arn:aws:iam::<acct>:user/papita-owner` and `region = us-east-2` to `~/.aws/config` | no `~/.aws/credentials` entries                 |
| D3  | `aws login --profile papita-owner`, then `aws sts get-caller-identity --profile papita-owner`                                         | browser sign-in with MFA; same-device only      |
| D4  | Run tests **T-A, T-B, T-C** from §17.12 against `papita-mfa-test`                                                                     | decides the agent path                          |
| D5  | Record the outcome in this doc and **delete `papita-mfa-test`**; remove it from the owner policy                                      |                                                 |

### Phase E: bootstrap IaC (🛡️/💻, once `stacks/aws-bootstrap` exists)

| #   | Step                                                                                                                                                                                                                                                                                                                                                                                                                                                       | Notes                                                                                                       |
| --- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------- |
| E1  | Get admin CLI credentials. **If T-B passed:** `papita-agent-session start --role papita-admin` (TOTP, source identity `papita-owner`). **Otherwise:** CloudShell as `papita-admin`                                                                                                                                                                                                                                                                         | 1 h credentials, keychain only                                                                              |
| E2  | Apply `stacks/aws-bootstrap` creating: the state bucket, `papita-boundary`, `papita-viewer`, **`papita-agent-ro`** (trust per §17.10/§17.12, deny list per §17.4), the GitHub OIDC provider and the CI roles                                                                                                                                                                                                                                               | bootstrap state stays in MinIO (S4). From CloudShell, use local state and copy the file to MinIO afterwards |
| E3  | **Verify with the IAM Policy Simulator** (console) for `papita-agent-ro`. **Must be denied:** `s3:GetObject` on the state bucket, `ssm:GetParameter`, `secretsmanager:GetSecretValue`, `kms:Decrypt`, `cognito-idp:ListUsers`, `ec2:DescribeInstanceAttribute`, `ssm:StartSession`, `sts:AssumeRole`, `ce:GetCostAndUsage`, `iam:CreateUser`. **Must be allowed:** `cloudfront:GetDistribution`, `route53:ListResourceRecordSets`, `ec2:DescribeInstances` | fail → fix before enabling the agent                                                                        |
| E4  | Clear the admin session (`papita-agent-session stop`)                                                                                                                                                                                                                                                                                                                                                                                                      |                                                                                                             |

### Phase F: enable the agent (💻, ~15 min)

| #   | Step                                                                                                                                                                                                                                                                  | Notes                                   |
| --- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | --------------------------------------- |
| F1  | Install the `papita-agent-session` / `papita-agent-creds` helper (§17.10) in dotfiles; credentials go to the OS keychain                                                                                                                                              | not in this repo                        |
| F2  | Add `[profile papita-agent-ro]` with `credential_process = <path>/papita-agent-creds` and `region = us-east-2`                                                                                                                                                        |                                         |
| F3  | Configure the agent's MCP servers: **AWS MCP Server** via a pinned `mcp-proxy-for-aws-cli` with `--profile papita-agent-ro --read-only`, endpoint `https://aws-mcp.us-east-1.api.aws/mcp`; **AWS Knowledge MCP** (no credentials). **Don't** add the billing/cost MCP | profile names only, no keys in MCP JSON |
| F4  | Start a session: `aws login --profile papita-owner` → `papita-agent-session start` (TOTP) → launch the agent                                                                                                                                                          | hourly gate                             |
| F5  | **Smoke test through the agent:** `sts get-caller-identity` shows `assumed-role/papita-agent-ro/papita-agent`; one allowed read succeeds; reading a state object and any write return `AccessDenied`                                                                  |                                         |
| F6  | **Check CloudTrail** for the agent's AssumeRole: `sourceIdentity = papita-agent`, MFA authenticated = true                                                                                                                                                            | confirms §17.12 end to end              |
| F7  | End of work: `papita-agent-session stop`, `aws logout`                                                                                                                                                                                                                |                                         |

### Phase G: optional, other agent surfaces (outside the new AWS account)

| #   | Step                                                                                                                                                                                         | Notes                      |
| --- | -------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- | -------------------------- |
| G1  | Tailscale admin console → create OAuth client **`agent-ro`** with the read-only scopes in §17.5; store its secret in the keychain                                                            | no tags, no write scopes   |
| G2  | Replace `pfsense-mcp`'s `TAILSCALE_API_KEY` fallback with `agent-ro`                                                                                                                         | removes an admin-level key |
| G3  | Kubernetes: create ServiceAccount `agent-readonly` bound to `view` + CRD read; per-session token `kubectl create token agent-readonly --duration=1h`; MCP `read_only = true` + deny `Secret` | §17.7                      |

### Ongoing (owner)

| Cadence          | Task                                                                                                                                                                                                                                                                                                |
| ---------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Every session    | `start` → work → `stop` + `aws logout`                                                                                                                                                                                                                                                              |
| Weekly           | Skim CloudTrail for `sourceIdentity = papita-agent` and `AccessDenied` spikes                                                                                                                                                                                                                       |
| Monthly          | Budget emails; skim CloudTrail for unexpected writes                                                                                                                                                                                                                                                |
| After 30–60 days | Trim `papita-agent-ro` from CloudTrail with the IAM Policy Simulator. Access Analyzer stays out of scope                                                                                                                                                                                            |
| Quarterly        | Review MFA devices, Tailscale OAuth secrets (rotate ≤ 90 d), and root break-glass material                                                                                                                                                                                                          |
| Incident         | 1) Remove `papita-agent-ro` from the owner policy (stops new sessions). 2) IAM → role `papita-agent-ro` → **Revoke active sessions** (invalidates the up-to-1 h credentials already issued). 3) `papita-agent-session stop`, `aws logout`. 4) Review CloudTrail for `sourceIdentity = papita-agent` |

## 19. Role of Terraform

This section consolidates Terraform's scope for **option H**. It supersedes the option-A resource
list in §9 Phase 1. Research only: none of these stacks exist yet.

### 19.1 Ownership matrix: who manages what

| Layer                                                                                                                                                           | Managed by                                                         | Why not Terraform (if not)                                                                                                                                                         |
| --------------------------------------------------------------------------------------------------------------------------------------------------------------- | ------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Account sign-up, root hardening, `papita-owner` + inline policy, `papita-admin` role, MFA devices, billing access                                               | **Manual** (§18 Phase A–B)                                         | root of trust: a bad apply must never be able to lock the owner out                                                                                                                |
| Domain **purchase**                                                                                                                                             | **Manual** (Route 53 console)                                      | a non-refundable billing action; Terraform then **adopts** the domain with `aws_route53domains_registered_domain` (never `aws_route53domains_domain`, which purchases/deregisters) |
| Reserved Instance purchase, CloudFront flat-rate **plan subscription**                                                                                          | **Manual**                                                         | purchase/billing actions; Terraform support for plan subscription is unconfirmed                                                                                                   |
| State bucket, permissions boundary, viewer/agent roles, GitHub OIDC provider, CI roles, account baseline (CloudTrail, Budgets, S3 account BPA, password policy) | **Terraform: `stacks/aws-bootstrap`**                              | Access Analyzer is out of scope. C1–C3 and C5 in §18 can start manual and be imported later                                                                                        |
| DNS records, ACM, CloudFront + WAF, Cognito, relay VPC/SG/instance/role, cert-manager IAM user + policy                                                         | **Terraform: `stacks/aws-edge`**                                   | —                                                                                                                                                                                  |
| Proxmox guests (VMs/LXCs)                                                                                                                                       | **Terraform: existing hub + stacks**                               | unchanged; only their **state backend** moves to S3 (§12)                                                                                                                          |
| Cluster add-ons (Gateway API CRDs, Envoy Gateway, cert-manager, Tailscale operator, shared policies, agent RBAC)                                                | **Manifests/Helm in `stacks/k8s-ha/addons/`**, applied out-of-band | matches the repo's current pattern (no `kubernetes`/`helm` provider in use); keeps cluster credentials out of Terraform state                                                      |
| Piggies app (HTTPRoute, values)                                                                                                                                 | **Hub Helm integrator** (`connectors/helm.clients.registry.yaml`)  | existing deploy path                                                                                                                                                               |
| Tailscale policy file + tests                                                                                                                                   | **`tailscale/gitops-acl-action`** from git (§17.6, §17.11)         | purpose-built test/apply flow; no Tailscale provider needed                                                                                                                        |
| Tailscale OAuth/WIF clients                                                                                                                                     | **Manual** (admin console)                                         | few, rarely changed; secrets never enter Terraform state                                                                                                                           |
| Router (OpenWrt)                                                                                                                                                | **None under H** besides Tailscale grants                          | no inbound changes                                                                                                                                                                 |
| Secret **values** (cert-manager key, Cognito client secret, origin-verify header)                                                                               | **Out-of-band** into k8s Secrets / GitHub Environment secrets      | keep plaintext out of git; minimize what sits in state (S1)                                                                                                                        |
| Agent helper (`papita-agent-session`), MCP config                                                                                                               | **Owner dotfiles**                                                 | workstation tooling, not infrastructure                                                                                                                                            |

### 19.2 Stacks and state layout

| Stack                                   | Purpose                          | State location / key                                                    | Applied by                                               | Pipeline                                                                                                                              |
| --------------------------------------- | -------------------------------- | ----------------------------------------------------------------------- | -------------------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------- |
| `stacks/aws-bootstrap`                  | foundation (19.1 row 4)          | **MinIO** `aws/bootstrap/terraform.tfstate` (avoids self-reference, S4) | owner as `papita-admin` (TOTP CLI session or CloudShell) | **manual**; registered with `live: false` so CI only validates/fixture-plans it                                                       |
| `stacks/aws-edge`                       | public edge + relay (19.1 row 5) | **S3** `aws/aws-edge/terraform.tfstate`, `use_lockfile = true`          | `papita-tf-apply-aws` (OIDC)                             | Terraformer: plan on PR (`papita-tf-plan`), `terraformer apply` behind the `papita-lab-aws` Environment, on runner label `papita-aws` |
| `envs/lab` (hub)                        | Proxmox facts/contract           | **S3** `proxmox-lab/lab/terraform.tfstate`                              | `papita-tf-state-lab`                                    | existing Terraformer flow                                                                                                             |
| `stacks/{k8s-ha,k8s-monitor,misc-core}` | Proxmox guests                   | **S3** `clients/<id>/lab/terraform.tfstate`                             | `papita-tf-state-lab`                                    | existing Terraformer flow; `terraform_remote_state` blocks repointed to S3                                                            |

Per-prefix IAM keeps the lab runner (`papita-tf-state-lab`) out of the `aws/*` keys, which hold
the Cognito client secret, and keeps AWS roles out of the Proxmox prefixes.

### 19.3 What `stacks/aws-edge` contains (option H)

- **DNS:**
  - import the zone (`aws_route53_zone`)
  - `aws_route53domains_registered_domain` (name servers, transfer lock, auto-renew, privacy)
  - CAA records
  - ALIAS `*.example.com` → CloudFront
  - `origin.example.com` `AAAA` → relay
- **TLS:** `aws_acm_certificate` `*.example.com` + apex, DNS-validated, created with the aliased `aws.us_east_1` provider (CloudFront only accepts certificates from `us-east-1`).
- **Edge:**
  - `aws_cloudfront_distribution`: IPv6 origin, `https-only`, custom origin header `X-Origin-Verify`
    from a **sensitive** variable, managed policies only (IDs in §2)
  - `aws_wafv2_web_acl` (scope `CLOUDFRONT`, ≤ 5 rules)
- **Identity:**
  - Cognito user pool (admin-create-only, TOTP MFA), prefix domain, confidential app client
  - outputs: issuer and client ID; the client secret is a sensitive output, copied once into a
    k8s Secret by hand
- **Relay:**
  - VPC with an Amazon-provided IPv6 /56, IPv6-only subnet, IGW, routes
  - SG: inbound 443 from the `com.amazonaws.global.ipv6.cloudfront.origin-facing` prefix list;
    outbound 443, UDP 3478 and UDP 41641
  - launch template: AL2023 **minimal** arm64, 2 GiB gp3, IMDSv2, `papita-relay` instance profile,
    user data that installs Tailscale/HAProxy and joins via WIF
  - `aws_instance` (the RI is bought manually to match)
- **IAM workload principals:** `papita-relay` role (custom Session Manager minimum + WIF); the
  `papita-certmanager` user + record-scoped policy (**no `aws_iam_access_key`**; key created by
  hand).
- **Guards:**
  - `prevent_destroy` on the zone, domain, distribution, Cognito pool and relay role
  - `default_tags` (`papita:stack`, `papita:owner`), which the apply role's tag conditions rely on

### 19.4 Guardrails Terraform must respect

| Area             | Rule                                                                                                                                                        | Ref         |
| ---------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------- | ----------- |
| Versions         | Terraform `~> 1.11` everywhere (≈ 20 pins today); `hashicorp/aws ~> 6.69`; lock files for linux_amd64 + darwin_arm64                                        | §12.5, H10  |
| Credentials      | GitHub OIDC only; no static AWS keys in CI; MinIO creds off `AWS_*` env vars                                                                                | H1, R11     |
| Secrets in state | no `aws_iam_access_key`; secret-bearing variables `sensitive = true`; state bucket readable only by CI roles (agent explicitly denied)                      | S1, §17.4   |
| Plan output      | summaries only in PR comments; artifacts kept 3 days; key-pattern guard                                                                                     | H4          |
| Destruction      | `prevent_destroy` + CI block on deletes of protected addresses unless the owner adds `allow-destroy`                                                        | H9          |
| Policy-as-code   | conftest rules for AWS (no public S3, TLS-only, `https-only` origin, `CachingDisabled` default, no `*:*` IAM, no `external`/`local-exec` in `stacks/aws-*`) | H8, G10     |
| Drift            | weekly scheduled plan with `papita-tf-plan` → issue on drift                                                                                                | H11         |
| Repo integration | `stacks.registry.yaml` entries for both stacks; `iac.schema.json` needs a stack kind without a Proxmox `WorkloadRequest` manifest (or an AWS asset type)    | §9, G-items |
| Agent            | the agent **never** runs `terraform apply`; it opens PRs, and plans/applies run in CI under the roles above                                                 | §17.5       |

### 19.5 Order of operations

1. **Manual:** §18 Phases A–D (account, owner, baseline, MFA tests); buy the domain; subscribe the
   distribution's flat-rate plan once the distribution exists.
2. **Terraform `aws-bootstrap`**, applied manually by the owner (§18 Phase E).
3. **State migration:** bump Terraform to ≥ 1.11, then migrate the hub and the Proxmox stacks from
   MinIO to S3 (§12.5); set up the nightly S3 → MinIO mirror.
4. **Terraform `aws-edge`** via Terraformer. Buy the RI after the instance type is confirmed.
5. **Cluster add-ons** (manifests/Helm), plus out-of-band Secrets from Terraform outputs.
6. **Tailscale policy** via GitOps, with tests (§17.11).
7. **Piggies app** via the Helm integrator.
8. **Agent enablement** (§18 Phase F).

### 19.6 Terraform → cluster/app handoffs

| Terraform output                  | Consumer                                                                                   | Transfer                                                                                                         |
| --------------------------------- | ------------------------------------------------------------------------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| Cognito issuer URL, client ID     | Envoy Gateway `SecurityPolicy`                                                             | committed in the addon manifests (not secret)                                                                    |
| Cognito client secret (sensitive) | k8s Secret `cognito-client`                                                                | owner copies once with `terraform output -raw` in a trusted shell, then `kubectl create secret`; never committed |
| Origin-verify header value        | CloudFront (Terraform var from a GitHub Environment secret) and k8s Secret `origin-verify` | same value from the password manager into both; rotate both together (R18)                                       |
| `papita-certmanager` user ARN     | cert-manager `ClusterIssuer`                                                               | key created by hand → k8s Secret `route53-certmanager`                                                           |
| Relay role ARN                    | Tailscale WIF trust (subject)                                                              | entered once in the Tailscale admin console                                                                      |
| Hosted zone ID                    | cert-manager `ClusterIssuer` (`hostedZoneID`)                                              | committed (not secret)                                                                                           |

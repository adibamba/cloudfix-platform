# CloudFix Platform

An Azure landing zone that can only be changed through code review. Every change is a pull request: tflint and checkov scan it, Terraform posts the plan as a comment, dev deploys automatically, and prod waits for my approval. GitHub Actions signs in to Azure with OIDC and a managed identity, so no password or client secret is stored anywhere. Azure Policy blocks public IPs, wrong regions and untagged resources, even for changes made outside the pipeline.

> **Lab project.** A realistic scenario built in my own Azure subscription, not client work. Everything below is committed and was run for real; the screenshots are from those runs.

**[Watch the series](#video-series)** · **[Architecture](#architecture)** · **[Beginner runbook](WALKTHROUGH.md)** · **[Decisions](docs/decisions/)** · **[Build journal](docs/journal.md)** · **[Troubleshooting log](docs/troubleshooting.md)**

| Stage | Status |
|---|---|
| 1–2 · Repo, remote state | Done |
| 3 · OIDC, no stored secrets | Done |
| 4–6 · Local checks, PR pipeline, approval gate, scanner and push tests | Done |
| 7–9 · Network, Key Vault and policy proven | Done |
| 10–11 · App on Container Apps, secret from Key Vault | Done |
| 12–13 · Drift detection, cost on every pull request | Done |
| 14 · Destroy and rebuild from code (7 min 8 s) | Done |
| 15 · README, LinkedIn, video series | Done |

## The problem (lab scenario)

A small company runs Azure by clicking in the portal. Nobody reviews changes, nobody can say what changed last week or who changed it, the deployment pipeline holds a long-lived secret, and mistakes (a public IP here, a resource in the wrong region there) are found by accident, if at all.

In plain words: the cloud is like a city where companies build their houses. Building by hand means doors get left open, houses go up in the wrong place, and keys get hidden under the doormat. This project writes the city down as instructions, sends every change through a checkpoint, gives the builder a one-time pass instead of a key, and lets the city enforce its own rules.

## Architecture

![Architecture](docs/architecture.png)

- **GitHub → Azure:** each workflow run gets a short-lived OIDC token from GitHub. Azure trusts it only if the subject matches one of four federated credentials on `id-github-cloudfix` (main, pull requests, the dev environment, the prod environment), using GitHub's immutable owner and repo IDs.
- **Terraform state:** an Azure Storage account created by a script, with Entra ID auth only (shared keys off), blob versioning and lease locking.
- **Network:** hub `vnet-hub-dev` (10.0.0.0/16) and spoke `vnet-spoke-app-dev` (10.1.0.0/16), peered both ways. NSGs deny the internet by default; the app subnet allows only HTTPS.
- **Guardrails:** Azure Policy for allowed locations (subscription), deny public IP and require an `owner` tag (workload resource group), and a monthly budget with email alerts.
- **Secrets:** Key Vault with the RBAC model. Only the pipeline identity has a secrets role; every access attempt is logged to Log Analytics.

## How a change flows

1. Branch, commit. Pre-commit runs `terraform fmt`, `validate` and tflint locally.
2. Pull request. `terraform-pr` runs tflint and checkov, then plans dev and prod and posts both plans as comments.
3. The `main` ruleset requires `checks`, `plan (dev)` and `plan (prod)` to pass. Nobody can push straight to `main`, including me.
4. Merge. `terraform-apply` deploys dev, then pauses prod until I approve it in the `prod` environment.

## Key decisions and trade-offs

| ADR | Decision | Main trade-off |
|---|---|---|
| [0001](docs/decisions/0001-state-in-azure-storage-with-entra-id-auth-and-versioning.md) | State in Azure Storage, Entra ID auth, versioning | Created by a script, outside Terraform; region forced to East US |
| [0002](docs/decisions/0002-oidc-with-a-managed-identity-not-a-client-secret.md) | OIDC with a managed identity, not a client secret | Trust depends on exact subject strings |
| [0003](docs/decisions/0003-scan-infrastructure-code-on-every-pull-request.md) | Lint and scan every pull request, block the merge on failure | About a minute per PR; skips need a written reason |
| [0004](docs/decisions/0004-prod-waits-for-a-human-approval.md) | Dev deploys automatically, prod waits for approval | Slower prod changes, by design |
| [0005](docs/decisions/0005-hub-and-spoke-without-azure-firewall.md) | Hub and spoke without Azure Firewall | No egress inspection, to stay within student credit |
| [0006](docs/decisions/0006-key-vault-lab-trade-offs.md) | Key Vault with RBAC; public endpoint, no purge protection in the lab | Protected by identity, not network |

## Proof it works

| | |
|---|---|
| **Dev deployed by the pipeline** ![](docs/screenshots/05-dev-apply-green.png) | **Prod waits for a human** ![](docs/screenshots/06-approval-waiting.png) |
| **Insecure code: checkov fails, merge blocked** ![](docs/screenshots/05-merge-blocked.png) | **Direct push to main refused** ![](docs/screenshots/06-push-refused.png) |
| **Hub and spoke peered** ![](docs/screenshots/07-peering-hub.png) | **Owner of the subscription, still Forbidden by RBAC** ![](docs/screenshots/08-kv-forbidden.png) |
| **Public IP, wrong region, no tag: all denied by policy** ![](docs/screenshots/09-policy-denied.png) | **Follow the rules and it's allowed** ![](docs/screenshots/09-policy-allowed.png) |
| **App in Azure reads its Key Vault secret, no password** ![](docs/screenshots/11-info-azure.png) | **A portal change caught as drift** ![](docs/screenshots/12-drift-issue.png) |
| **A price on every pull request** ![](docs/screenshots/13-infracost.png) | **Rebuilt from code: dev in 7 min 8 s** (destroy took 25 min, mostly the Container Apps environment) |

## What went wrong and how I fixed it

The full log is in [docs/troubleshooting.md](docs/troubleshooting.md). The three I learned most from:

- **The script said "ready" but nothing was created.** PowerShell doesn't stop when an external command like `az` fails, even with `$ErrorActionPreference = 'Stop'`. The state script printed success after the storage account was refused, and `terraform init` then failed with `no such host`. Fix: a wrapper that checks `$LASTEXITCODE` after every `az` call. Lesson: never trust the last line of a script; check that the thing exists.
- **OIDC sign-in failed: no matching federated identity.** Repos created after July 2026 send an immutable subject that includes the owner and repo IDs. The error message printed the exact subject GitHub sent, and comparing it with what Azure trusted found the problem in a minute. The script now builds the new format.
- **I cancelled a deployment halfway.** Azure finished creating three resources after Terraform was killed, so the rerun failed with "already exists". I imported them with `terraform import`, confirmed the plan showed `0 to destroy`, and reran the pipeline. Nothing was recreated.

## Video series

All 8 videos (intro plus 7 episodes) are live on the CloudFix with Abdoulie A YouTube channel: [start with the intro](https://www.youtube.com/watch?v=-DVCqIz4sSU).

| | Episode |
|---|---|
| <img src="docs/video/ep0-thumb.jpg" width="240"> | **[Intro](https://youtu.be/-DVCqIz4sSU):** what the platform does, explained so a 10-year-old can follow |
| <img src="docs/video/ep1-thumb.jpg" width="240"> | **[Ep 1](https://youtu.be/zriGjILTPNM) · Where Terraform keeps its memory:** remote state, a closed region, a script that lied |
| <img src="docs/video/ep2-thumb.jpg" width="240"> | **[Ep 2](https://youtu.be/e6JIzekmPx4) · No passwords in my pipeline:** OIDC with a managed identity |
| <img src="docs/video/ep3-thumb.jpg" width="240"> | **[Ep 3](https://youtu.be/dKm36jY8CN8) · Nobody pushes to production:** the PR pipeline, the approval gate, recovering with `terraform import` |
| <img src="docs/video/ep4-thumb.jpg" width="240"> | **[Ep 4](https://youtu.be/taH-X-jks5k) · I tried to break my cloud:** proving the network, Key Vault and policies |
| <img src="docs/video/ep5-thumb.jpg" width="240"> | **[Ep 5](https://youtu.be/NljK8eHf8kY) · Shipping my app with no passwords:** Container Apps, Key Vault with a managed identity, a change going live |
| <img src="docs/video/ep6-thumb.jpg" width="240"> | **[Ep 6](https://youtu.be/GE_ftH_4mJk) · Someone changed my cloud:** drift detection catches a portal change, Infracost on every pull request |
| <img src="docs/video/ep7-thumb.jpg" width="240"> | **[Ep 7](https://youtu.be/bPHpHdSDBj8) · I deleted everything:** destroy and rebuild from code in 7 minutes 8 seconds |

## How to deploy

You need an Azure subscription where you're Owner, a GitHub account, and Azure CLI, Terraform, Git, the GitHub CLI and pre-commit. Then:

```powershell
.\scripts\bootstrap-state.ps1 -Location eastus
.\scripts\bootstrap-oidc.ps1 -Repo <you>/cloudfix-platform -StateAccount <state account>
gh api --method POST repos/<you>/cloudfix-platform/rulesets --input scripts/branch-ruleset.json
```

Then open your first pull request. Every step, with explanations, expected output and the errors I hit, is in the [beginner runbook](WALKTHROUGH.md).

## Security and production gaps

This is a lab, so some production controls are deliberately left out (each is explained in its ADR):

- Azure Firewall or an NVA in the hub, with forced tunnelling for spoke egress
- Private endpoints for Key Vault and the state account, with self-hosted runners inside the network
- Separate subscriptions per environment under management groups
- A read-only identity for plans and a separate one for applies; a condition on the RBAC Administrator role
- Defender for Cloud, image scanning and signing, purge protection, `prevent_destroy`, longer log retention

## Skills shown

Terraform · Azure · GitHub Actions · OIDC workload identity federation · Azure Policy · Azure RBAC · hub-and-spoke networking · NSGs · Key Vault · Log Analytics · tflint · checkov · pre-commit · branch rulesets · `terraform import` · PowerShell · architecture decision records

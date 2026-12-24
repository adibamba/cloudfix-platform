# CloudFix Platform

<!-- 1. SUMMARY: fill this in last. Many readers stop here, so it has to land. Example shape:
An Azure landing zone that is only ever changed through code review. Every change is a pull request:
Terraform plans it, tflint and checkov scan it, I approve it, and GitHub Actions deploys it with OIDC,
so no secret is stored anywhere. A nightly job opens an issue if anyone changes Azure by hand.
The whole environment rebuilds from code in N minutes (measured). Built and filmed end to end as a lab.
-->

> **Lab project.** A realistic scenario built in my own Azure subscription, not client work.

[Video walkthrough](#) · [Architecture](docs/architecture.png) · [Build walkthrough](WALKTHROUGH.md)

## The problem (lab scenario)
<!-- 2. A small company runs Azure by clicking in the portal. Nobody reviews changes, nobody knows what
changed last week, the deployment pipeline holds a long-lived secret, and the bill surprises them.
Name what it costs them today. -->

## Architecture
<!-- 3. docs/architecture.png + a short "what talks to what" list:
- GitHub Actions -> Azure: OIDC token exchanged for the id-github-cloudfix managed identity
- Container app -> Key Vault: its own managed identity, Key Vault Secrets User
- Key Vault, Container Apps -> Log Analytics: diagnostics and alerts -->

## Key decisions and trade-offs
<!-- 4. One or two lines per ADR in docs/decisions/: what I chose, what I rejected, why. -->

## Proof it works
<!-- 5. Screenshots from docs/screenshots/: plan comment, checkov failure, approval gate, refused push,
policy denial, live /info, new revision, drift issue, cost comment. -->

## What went wrong and how I fixed it
<!-- 6. The best two or three real entries from docs/troubleshooting.md: symptom, what I checked, cause, fix. -->

## How to deploy
<!-- 7. Prerequisites, then: scripts/bootstrap-state.ps1, scripts/bootstrap-oidc.ps1, branch ruleset,
first PR. Full commands in WALKTHROUGH.md. -->

## Security and production gaps
<!-- 8. Azure Firewall or an NVA in the hub; private endpoints for Key Vault and state storage with
self-hosted runners; separate subscriptions per environment under management groups; a read-only
identity for plan and a separate one for apply; Defender for Cloud; image scanning and signing;
purge protection and prevent_destroy on; longer log retention. -->

## Skills shown
Terraform · Azure · GitHub Actions · OIDC workload identity federation · Azure Policy · Azure RBAC ·
Hub-and-spoke networking · Key Vault · Container Apps · Docker · FastAPI · pytest · tflint · checkov ·
Infracost · drift detection · architecture decision records

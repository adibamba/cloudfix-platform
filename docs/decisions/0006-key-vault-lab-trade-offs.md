# 0006 · Key Vault: RBAC access, public endpoint and no purge protection in the lab

Status: accepted
Date: 2026-12-24

## Context

The app will need secrets, such as an API key, and they must never live in the code, the pipeline or the Terraform files. Azure Key Vault is the standard place for them. Some of Key Vault's strongest protections, though, make a lab hard to tear down and rebuild, or need infrastructure I don't have, like private networking for the pipeline.

## Decision

- **RBAC permission model** (`rbac_authorization_enabled = true`), not the older access policies. Access is a normal Azure role assignment, so it shows up in the same place as all other permissions and can be audited the same way.
- **Only the pipeline identity can read or write secrets** (*Key Vault Secrets Officer*). My own account, although it owns the subscription, has no secrets role. I tested this: `az keyvault secret list` as me returns **Forbidden** with `ForbiddenByRbac`. Managing the vault and reading what's inside it are separate permissions.
- **Every access is logged.** The vault's `audit` logs go to the Log Analytics workspace, so successful reads and denied attempts both leave a record.
- **Lab trade-off 1: public endpoint on.** GitHub-hosted runners come from changing internet addresses, so they couldn't reach a vault that only allows private network access.
- **Lab trade-off 2: purge protection off, soft delete 7 days.** With purge protection on, a deleted vault and its name stay locked for up to 90 days, which breaks the weekly tear-down and rebuild. checkov flags this (`CKV_AZURE_110`), and I skip that one rule with a comment pointing to this ADR.

## Rejected options

- **Access policies:** the older model, with a separate permission system that's easy to forget during an audit.
- **Secrets as GitHub secrets or Terraform variables:** they would end up in state files, logs and more places that need protecting.
- **Private endpoint now:** the right production answer, but GitHub-hosted runners can't reach it without a self-hosted runner inside the network.

## Consequences

- Secret values never appear in code, plans or pipeline logs. The app will read them at runtime through its own managed identity (Stage 11).
- Anyone with the right role can reach the vault from the internet. Authentication and RBAC are what protect it, not the network.
- A deleted vault can be purged straight away, so a mistake is less recoverable than in production.
- **In production:** purge protection on, public network access off, a private endpoint in the hub, self-hosted runners inside the network (or a deployment agent), and alerts on denied secret reads.

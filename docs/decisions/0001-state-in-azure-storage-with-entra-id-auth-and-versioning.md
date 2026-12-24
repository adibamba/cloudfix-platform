# 0001 · Keep Terraform state in Azure Storage, signed in with Entra ID, with versioning on

Status: accepted
Date: 2026-12-24

## Context

Terraform has to remember what it built, and it keeps that in a state file. On my laptop that file would be lost if the disk died, the pipeline couldn't see it, and two runs at once could overwrite each other. So state has to live somewhere shared.

The awkward part is that the place holding the state can't be built by the same Terraform that uses it. Something has to exist first. I create it once with `scripts/bootstrap-state.ps1` and leave it out of the Terraform code on purpose.

The state file also matters for security. It can contain secret values in plain text, so whoever can read it can read those.

## Decision

State lives in one storage account (`stcloudfixtf82571`, resource group `rg-cloudfix-tfstate`), in a container called `tfstate`, with one file per environment: `dev.tfstate` and `prod.tfstate`.

- Access goes through Entra ID (`use_azuread_auth = true`). Shared keys are turned off on the account, so there is no account key that could leak.
- Blob versioning is on, so a broken or deleted state file can be rolled back to an earlier version.
- The storage backend locks the file with a blob lease while a run is going, so two applies can't write at the same time.
- Only two identities can write: me, and the pipeline's managed identity (Storage Blob Data Contributor on this one account).

## Region

I wanted West Europe, as I'm based in Europe. Azure refused: *"The selected region is currently not accepting new customers."* My subscription isn't allowed to create new resources there right now. I moved everything to East US: the state account, both environments, and the allowed-locations policy. That was a constraint, not a preference. In a real company the region would follow data-residency rules and where the users are.

## Rejected options

- **State on my laptop:** the pipeline can't reach it and it has no locking.
- **Terraform Cloud / HCP:** works well, but it's another account and another place for credentials, and the point of this project is Azure.
- **Storage account with access keys:** simpler to set up, but a key in a pipeline secret is exactly the kind of long-lived credential I'm trying to avoid.
- **Managing the state account with Terraform itself:** chicken and egg. A one-off script is clearer and easy to rerun.

## Consequences

- No secrets for state anywhere: not in GitHub and not in a file.
- Anyone who runs Terraform needs the Storage Blob Data Contributor role on the account first. Role assignments take about a minute to apply, so the script waits 60 seconds before creating the container.
- The state account sits outside the code, so `terraform destroy` never touches it. That's intended, but it also means I have to remember it exists.
- In production I'd also add a delete lock on the account, private endpoints instead of public network access, and a second region for the state.

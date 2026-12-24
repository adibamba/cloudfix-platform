# 0002 · GitHub Actions signs in to Azure with OIDC and a managed identity, not a client secret

Status: accepted
Date: 2026-12-24

## Context

My pipeline has to sign in to Azure to run Terraform and deploy the app. The common way is to create an app registration with a client secret and paste the secret into GitHub. That secret is a long-lived password. It usually lasts months or years, someone has to remember to rotate it, and if it leaks through a log, a fork or a screenshot, anyone can use it until it expires.

I also expected app registrations could be a problem for me. University and student tenants often stop normal users from creating them.

## Decision

The pipeline uses OpenID Connect (OIDC) with a user-assigned managed identity, `id-github-cloudfix` in `rg-cloudfix-cicd`.

On every run, GitHub issues a short-lived signed token that says which repo, branch or environment the run comes from. Azure checks it against four federated credentials and only accepts these exact subjects:

- `repo:adibamba@105631205/cloudfix-platform@1509441487:ref:refs/heads/main` for pushes to main
- `repo:adibamba@105631205/cloudfix-platform@1509441487:pull_request` for plans on pull requests
- `repo:adibamba@105631205/cloudfix-platform@1509441487:environment:dev`
- `repo:adibamba@105631205/cloudfix-platform@1509441487:environment:prod`

The numbers are my GitHub account ID and the repo ID. GitHub has used this "immutable" subject format for new repos since July 2026. IDs never change and are never reused, so if I renamed or deleted the repo, someone else creating a repo with the old name couldn't inherit this trust. I first wrote the credentials in the old name-only format and sign-in failed. See the troubleshooting log.

Anything else, such as a fork, another branch or another repo, is refused.

The identity gets only the roles Terraform needs:

- **Contributor** on the subscription, to create resources
- **Resource Policy Contributor**, because Contributor can't assign policies
- **Role Based Access Control Administrator**, so Terraform can grant the Key Vault and app roles. This is the riskiest of the four, and in production I'd add a condition limiting which roles it can assign.
- **Storage Blob Data Contributor** on the state account only

GitHub stores the client, tenant and subscription IDs as repository *variables*, not secrets. They identify things but don't grant access on their own.

The `prod` environment requires my approval before a job can use it, so even a valid token from `main` can't touch prod until I say yes.

## Rejected options

- **App registration + client secret:** a long-lived password in GitHub, which is what this decision exists to avoid.
- **App registration + OIDC:** works the same way, but needs permission to create app registrations, which my tenant may not give me. A managed identity lives in a resource group I already control.
- **Service principal with a certificate:** better than a secret, but still a credential to store and rotate.

## Consequences

- There are no Azure credentials in GitHub at all. The Secrets page stays empty apart from the optional Infracost key.
- Nothing to rotate, and a leaked token is useless after about an hour.
- Trust depends on exact subject strings. Renaming the repo is now safe because the IDs stay the same, but a new branch or environment needs its own credential. I hit the branch-name problem early, when my local branch was still called `master`.
- The identity is created by a script (`scripts/bootstrap-oidc.ps1`), not by Terraform, for the same chicken-and-egg reason as the state account.
- In production I'd split it into a read-only identity for plans and a separate one for applies, and narrow the RBAC Administrator role with a condition.

# 0004 · Dev deploys automatically, prod waits for a human approval

Status: accepted
Date: 2026-12-24

## Context

Once a pull request is merged into `main`, the `terraform-apply` workflow deploys it. For dev that's what I want: quick feedback. For prod, an automatic apply means any mistake that slipped past the checks lands straight in the environment that matters. I want one deliberate moment before prod changes.

## Decision

`terraform-apply` runs in order: **dev first, then prod**.

- The `dev` job deploys as soon as the merge lands.
- The `prod` job uses the GitHub environment `prod`, which has me as a required reviewer. It only starts if dev succeeded, and then waits on a "Review deployments" button until I approve it.
- The prod environment's OIDC credential only accepts tokens from jobs running in that environment, so nothing else can sign in to Azure as prod.
- A `concurrency` group stops two applies from running at the same time.
- Nobody can push straight to `main`: the branch ruleset requires a pull request and blocks force-pushes and deletion, and nobody can bypass it, me included.

## Rejected options

- **Deploy prod on every merge:** fastest, but no chance to stop a bad change.
- **Separate branches per environment** (`dev`, `prod`): common, but branches drift apart and merges between them get messy. One branch with an approval gate keeps the code identical in both places.
- **Manual `terraform apply` from my laptop:** no record of who deployed what, and it needs my own credentials to have prod access.

## Consequences

- Prod only changes when I press approve, and GitHub records who approved and when.
- Dev and prod run the same code, only different `terraform.tfvars`.
- While I'm saving credit I cancel the waiting prod job, which leaves the run marked as cancelled. That's fine for a lab. A real team would approve it or have a scheduled release.
- Cancelling has a catch, which I learned the hard way: cancel only while prod is *waiting*. I once cancelled while dev was still applying, and three resources ended up in Azure but not in Terraform's state (see the troubleshooting log).
- In production I'd add a second reviewer, a wait timer, and deployment rules so only `main` can deploy to prod.

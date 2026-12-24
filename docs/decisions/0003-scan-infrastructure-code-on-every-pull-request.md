# 0003 · Check and scan the infrastructure code on every pull request

Status: accepted
Date: 2026-12-24

## Context

Terraform will happily build something insecure if the code says so: a storage account open to the internet, a vault without logging, a missing tag. Once it's deployed, it's real, and in a shared subscription someone else may already be relying on it. I want those mistakes caught while they're still just a line in a pull request.

I also work alone on this project, so there's no second person reviewing my code. The checks have to do part of that job.

## Decision

Checks run in two places.

**On my laptop, before a commit** (pre-commit hooks): `terraform fmt`, `terraform validate`, tflint, plus basic file hygiene and a check for private keys. These are fast and stop sloppy commits before they leave my machine.

**On every pull request** (`terraform-pr` workflow), and these block the merge:
- `checks`: fmt, validate, tflint with the azurerm ruleset, and **checkov** for security misconfigurations
- `plan (dev)` and `plan (prod)`: a real Terraform plan against Azure, posted as a comment on the pull request so I can read exactly what will be created, changed or destroyed
- `cost`: an Infracost estimate when an API key is set (optional, skipped otherwise)

The branch ruleset on `main` requires `checks`, `plan (dev)` and `plan (prod)` to pass, so a failing scan or a broken plan can't be merged, including by me.

When checkov flags something I've decided to accept, I skip that one rule with a comment in the code that explains why, so the exception is visible and reviewed rather than hidden in a config file.

## Rejected options

- **Scanning only on main, after merge:** by then the change is already being deployed.
- **Only local hooks:** they can be skipped with `--no-verify` and they don't run for anyone else.
- **A paid scanner:** checkov and tflint are free, widely used and good enough for this scale.

## Consequences

- I proved it works: a test pull request with a public storage account failed `checks`, and GitHub blocked the merge.
- Every pull request takes about a minute longer.
- Scanners give false positives sometimes, so each skip needs a written reason.
- The plan comment means the pull request page shows what will actually happen in Azure, not just the code diff.

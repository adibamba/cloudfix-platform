# 0009 · Check every day that Azure still matches the code

Status: accepted
Date: 2026-12-25

## Context

The pipeline and the branch rules make sure every change to the code is reviewed. They don't stop someone with access from changing Azure directly in the portal or the CLI. Those changes are invisible: the code still looks right, and the difference only shows up when the next apply undoes it, often at a bad moment.

## Decision

A scheduled workflow, `drift`, runs every day at 05:17 UTC (and on demand):

- It runs `terraform plan -detailed-exitcode` against dev with a read-only lock setting. Exit code 0 means no changes, 2 means differences, 1 means an error.
- On exit code 2 it **opens a GitHub issue** labelled `drift` with the plan inside, so someone sees what changed.
- On exit code 1 the run fails, so a broken check doesn't look like "no drift".

The fix is never another manual change. Either re-run `terraform-apply` to put Azure back to what the code says, or, if the change was right, add it to the code in a pull request.

## Rejected options

- **Only rely on RBAC:** fewer people with write access helps, but owners and break-glass accounts still exist.
- **Auto-apply on drift:** fixes it instantly, but could undo an emergency fix someone made on purpose without anyone deciding to.
- **Azure Policy alone:** blocks known-bad settings, but can't know every value the code expects.

## Consequences

- I tested it: I added an NSG rule called `manual-change` in the portal. The next drift run opened issue #12 showing Terraform would remove it. Re-running `terraform-apply` removed it, and the rule list showed only `allow-https-in` and `deny-internet-in` again (`docs/screenshots/12-drift-issue.png`).
- Terraform shows a change to inline NSG rules as the whole set removed and re-added, which looks alarming in the issue. Only the extra rule actually changes.
- GitHub pauses scheduled workflows after 60 days without repository activity, so the check stops if the repo goes quiet.
- **In production** I'd run it for every environment, send the result to Teams or Slack, and pair it with Azure Activity Log alerts for writes made outside the pipeline identity.

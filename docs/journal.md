# Build journal

One entry per work session, newest at the top. Add one with `scripts/new-journal-entry.ps1 -Step "2" -Title "remote state"`.

Each entry answers four questions:
- **Did:** what you built or changed
- **Proof:** screenshot or clip file names
- **Learned:** one thing you understand now that you didn't before
- **Next:** the next action

---

## 2026-12-24 · Steps 7–9: proving the landing zone works
Did: Checked every part of what Terraform built. Network: both networks exist with non-overlapping ranges (10.0.0.0/16 and 10.1.0.0/16), and both peerings are Connected and FullyInSync, in the CLI and the portal. The app NSG allows HTTPS at priority 100 and denies everything else from the internet at 4000. Key Vault: as subscription owner I still got Forbidden (`ForbiddenByRbac`) listing the secrets, because only the pipeline identity has a secrets role. Policy: a public IP, a resource in westus and a resource without an owner tag were all refused with `RequestDisallowedByPolicy`, and my own messages showed in the errors. A correctly tagged NSG in eastus was allowed, then deleted so it wouldn't cause drift. Wrote ADRs 0005 and 0006.
Proof: [07-peering-hub.png](screenshots/07-peering-hub.png), [07-peering-spoke.png](screenshots/07-peering-spoke.png), [07-peering-cli.png](screenshots/07-peering-cli.png), [08-kv-forbidden.png](screenshots/08-kv-forbidden.png), [09-policy-denied.png](screenshots/09-policy-denied.png), [09-policy-allowed.png](screenshots/09-policy-allowed.png); still to add: 08-kv-logs.png (the denied attempts in Log Analytics)
Learned: Owning a subscription doesn't mean you can read what's in it. Key Vault separates managing the vault from reading its secrets. Policy is checked by Azure on every request, so it protects the environment even from changes made outside the pipeline, which code scanning can't do. I also had to blur subscription and tenant IDs out of error messages before putting screenshots in a public repo.
Next: Stage 10, building and testing the app locally.

## 2026-12-24 · Steps 3–6: pipeline identity, local checks, first deployment
Did: Created the managed identity and its OIDC trust with `bootstrap-oidc.ps1`. The first `whoami` failed because GitHub now puts numeric owner and repo IDs in the token subject for new repos, so I fixed the script to build that format and reran it. Installed pre-commit and tflint, and watched a badly formatted commit get stopped. Turned on the branch ruleset, opened pull request #2, got green checks and plan comments (dev 25 to add, prod 24), and merged. The first apply was cancelled by mistake while dev was still running, which left three resources outside Terraform's state. I imported them, the plan showed only 2 left to add, and the rerun finished dev. Prod waited for approval as designed. Wrote ADRs 0002, 0003 and 0004.
Proof: [05-dev-apply-green.png](screenshots/05-dev-apply-green.png), [06-approval-waiting.png](screenshots/06-approval-waiting.png), [05-merge-blocked.png](screenshots/05-merge-blocked.png), [06-push-refused.png](screenshots/06-push-refused.png); still to add: 03-whoami-green.png, 05-plan-comment.png
Learned: An OIDC failure message contains the exact subject GitHub sent, so comparing it with what Azure trusts finds the problem in a minute. Cancelling Terraform mid-apply doesn't roll anything back. Azure keeps finishing what it started, and `terraform import` is how you hand those resources back to Terraform without recreating them.
Then the scanner test: pull request #4 added a storage account open to the public. checkov failed it (58 passed, 11 failed, all on that one resource), the plans never ran, and the merge button stayed grey. A direct `git push origin main` was refused with "Changes must be made through a pull request".
Next: Stages 7–9: check the network, Key Vault, policies and budget actually behave as intended.

## 2026-12-24 · Steps 1–2: repo skeleton and remote state
Did: Created the GitHub repo and pushed the skeleton: folders, docs templates, workflows and scripts. My local branch was called `master`, so the first push failed until I renamed it to `main`. The push set off `app-ci-cd`, whose deploy job failed because the Azure identity doesn't exist yet. Copilot offered a fix that would have hidden that, and I closed it without merging. Tried to create the state storage in West Europe, but Azure refused because the region isn't taking new customers, so I moved to East US. The first bootstrap script reported success even though nothing had been created, which I only found when `terraform init` couldn't find the storage account. I fixed the script to check every `az` call, then fixed a second Windows PowerShell 5.1 problem where a normal "not found" check crashed it. After that the account, container and role were created, `terraform init` connected to the remote backend, and `dev.tfstate` appeared in the `tfstate` container. Wrote ADR 0001 and five troubleshooting entries. Switched both environments to East US in `terraform.tfvars`.
Proof: _add screenshots: blob list showing dev.tfstate, successful terraform init, the closed Copilot pull request_
Learned: PowerShell doesn't stop when `az` fails unless you check `$LASTEXITCODE` yourself, so a script can say "ready" after failing on its first step. Never trust the last line of a script; check the resource exists. Azure can also refuse a region for a whole subscription. On the Git side, I learned that `git stash` → `git pull --rebase` → `git push` → `git stash pop` is how to sync when you have local edits, and that a conflict after `stash pop` keeps the stash until you drop it.
Next: Step 3. Run `bootstrap-oidc.ps1`, then the `whoami` workflow to prove GitHub can sign in to Azure without a stored secret.

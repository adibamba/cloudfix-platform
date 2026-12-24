# Troubleshooting log

Write an entry the moment something breaks, before you fix it. Only real problems you hit.
The best two or three go into the README's "What went wrong" section.

---

## Pre-commit hooks failed with a WSL error: two bash.exe files on Windows
**Step:** 6
**Symptom:** A commit silently did nothing. Running the hooks by hand showed the three Terraform hooks failing with
`WSL (10 - Relay) ERROR: CreateProcessCommon:818: execvpe(/bin/bash) failed: No such file or directory`.
Just before that, in a new terminal, tflint wasn't found at all (`tflint: command not found`).
**What I checked:** The Terraform hooks are bash scripts. `(Get-Command bash).Source` showed `C:\Windows\System32\bash.exe`, which is the WSL launcher, not Git's bash. I don't have a Linux distribution installed in WSL, so it had nothing to run.
**Cause:** Windows has two `bash.exe` files: Git for Windows' bash and WSL's. To get tflint found, I'd reloaded the PATH from the system settings. That put `System32` ahead of Git's folder, so the wrong bash ran.
**Fix:** Put Git's bash first: `$env:Path = "C:\Program Files\Git\bin;" + $env:Path`, and added the same folder to the front of my user PATH so new terminals get it. After that, all hooks passed.
**Prevention:** When a hook fails strangely on Windows, check which program actually runs with `Get-Command`. The order of the PATH decides which of two programs with the same name wins.
**Proof:** _add screenshot_

---

## Cancelled the apply too early: resources in Azure that Terraform didn't know about
**Step:** 5
**Symptom:** My first `terraform-apply` run was meant to finish dev and then wait for approval on prod, which I'd cancel to save credit. I cancelled it after about 50 seconds without checking which job was running, and dev was still mid-apply. On the rerun, dev failed with three errors:
`RoleAssignmentExists: The role assignment already exists`, and two `a resource with the ID "...|diag-to-law" / ".../cloudfix-deny-public-ip" already exists - to be managed via Terraform this resource needs to be imported into the State`.
**What I checked:** The portal showed the resource group already had the vault, the networks and Log Analytics, so most of the apply had worked. Terraform saves its state as it goes, and the state lock had been released (`az storage blob show ... --query properties.lease.state` said `available`). The rerun's plan said 5 to add, and 3 of those were exactly the resources in the errors.
**Cause:** When the job was cancelled, Terraform was killed while Azure was still creating three resources. Azure finished them anyway, but Terraform never recorded them in state. On the rerun it tried to create them again, and Azure said they already exist.
**Fix:** I imported each one into the state from my laptop, so Terraform took ownership without touching them:
`terraform import module.keyvault.azurerm_role_assignment.deployer_secrets_officer <id>`, the same for the diagnostic setting and the policy assignment. `terraform plan` then showed `2 to add, 0 to change, 0 to destroy`, so nothing would be recreated. I reran the pipeline, rather than applying from the laptop, and dev finished green.
**Prevention:** Only cancel a run when prod is in *Waiting for review*, never while a job is applying. If a cancelled apply leaves orphans, import them: deleting and recreating would cause downtime in a real environment.
**Proof:** _add screenshot_

---

## whoami failed: "No matching federated identity record found"
**Step:** 3
**Symptom:** The `whoami` workflow failed on `azure/login` with
`AADSTS700213: No matching federated identity record found for presented assertion subject 'repo:adibamba@105631205/cloudfix-platform@1509441487:ref:refs/heads/main'`.
**What I checked:** I compared the subject in the error with the federated credentials on the identity (`az identity federated-credential list ... --query "[].subject"`). Mine said `repo:adibamba/cloudfix-platform:ref:refs/heads/main`. GitHub was sending the same thing with two numbers added.
**Cause:** Since July 2026, GitHub uses an "immutable" subject format for new repositories, which adds the owner ID and repo ID: `repo:owner@ownerId/repo@repoId:...`. My repo is new, so it gets the new format. The script still wrote the old name-only one, and Azure needs an exact match.
**Fix:** The script now looks up both IDs with `gh api repos/adibamba/cloudfix-platform` and builds the subjects in the new format. It updates existing credentials whose subject is wrong instead of skipping them. Then I reran it and the `whoami` workflow.
**Prevention:** When OIDC fails, read the subject in the error message first and compare it character by character with what Azure trusts. The new format is also safer: a repo deleted and recreated with the same name gets a new ID, so it can't reuse my trust.
**Proof:** _add screenshot_

---

## The bootstrap script crashed on a "not found" it was supposed to expect
**Step:** 2
**Symptom:** Rerunning `bootstrap-state.ps1` stopped at the line that checks whether the storage account already exists:
`az.cmd : ERROR: (ResourceNotFound) The Resource 'Microsoft.Storage/storageAccounts/stcloudfixtf82571' ... was not found` with `NativeCommandError`.
**What I checked:** The account really didn't exist. I had deleted the resource group to start clean, so "not found" was the right answer. The script just wasn't letting it through.
**Cause:** A quirk in Windows PowerShell 5.1. With `$ErrorActionPreference = 'Stop'`, anything a native program writes to stderr becomes a terminating error, even when you redirect it with `2>$null`. So the "does it exist?" check killed the script instead of returning nothing.
**Fix:** A small helper, `Get-AzOrNull`, switches the error preference to `Continue` for that single call and returns `$null` if `az` fails. Real failures still go through `Invoke-Az`, which stops the script.
**Prevention:** Keep "is it there?" checks and "do this" commands apart, and test scripts in Windows PowerShell 5.1 as well as PowerShell 7, because they behave differently here.
**Proof:** _add screenshot_

---

## The script said "ready" but the storage account was never created
**Step:** 2
**Symptom:** `terraform init` failed with
`dial tcp: lookup stcloudfixtf82571.blob.core.windows.net: no such host`.
**What I checked:** "No such host" means the name doesn't resolve, so the account wasn't there. I scrolled back through the script output and found the real error near the top. The account create had failed, and the script kept going and printed "State storage ready" at the end anyway.
**Cause:** PowerShell doesn't stop when an external command like `az` fails, even with `$ErrorActionPreference = 'Stop'`. That setting only covers PowerShell's own commands. So one failure turned into a list of follow-on errors (`ParentResourceNotFound`, `argument --scope: expected one argument`) and a false success message. The bash version didn't have this problem because `set -e` stops on any failing command.
**Fix:** Every `az` and `gh` call now goes through a wrapper that checks `$LASTEXITCODE` and throws on failure, so the script stops at the first error and shows it.
**Prevention:** Never trust a script's final "done" line. Check the thing exists: `az storage account show`, then `az storage blob list` once `init` has run.
**Proof:** _add screenshot_

---

## West Europe isn't accepting new customers
**Step:** 2
**Symptom:** `(RequestDisallowedByAzure) Resource 'stcloudfixtf82571' was disallowed by Azure: The selected region is currently not accepting new customers.`
**What I checked:** Not a policy of mine and not a typo. It's a capacity restriction on the subscription. I created the account in the portal and East US was accepted.
**Cause:** Azure limits which regions some subscription types can create resources in.
**Fix:** Moved everything to East US: the state account, `location` and `allowed_locations` in both `terraform.tfvars`, and the script defaults. Recorded in ADR 0001.
**Prevention:** Check the region before writing it into code. A quick `az storage account create` test, or a look at what the subscription allows, takes a minute.
**Proof:** _add screenshot_

---

## The first push started a deploy that couldn't work yet, and Copilot offered to "fix" it
**Step:** 1
**Symptom:** The `deploy` job in `app-ci-cd` failed on `azure/login`: no client ID or tenant ID. GitHub Copilot opened a pull request that made the job skip the Azure steps with a warning when those variables are missing.
**What I checked:** The variables (`AZURE_CLIENT_ID`, `AZURE_TENANT_ID`, `AZURE_SUBSCRIPTION_ID`) are only created by `bootstrap-oidc.ps1` in Step 3. I had pushed the workflows before the identity existed, so the failure was expected.
**Cause:** Workflows run as soon as they reach `main`, whether or not the cloud side is ready.
**Fix:** I closed Copilot's pull request without merging. Its change would have turned the run green while deploying nothing. If a variable were deleted or renamed later, every app change would look deployed while nothing reached Azure. A deploy pipeline should fail loudly when it's misconfigured, and mine already did.
**Prevention:** Bootstrap the identity before pushing workflows, or push the workflows last.
**Proof:** _add screenshot_

---

## `git push` failed: "src refspec main does not match any"
**Step:** 1
**Symptom:** `git push -u origin main` gave `error: src refspec main does not match any`, and `git status` said `On branch master`.
**What I checked:** The commit was there. The branch just had a different name.
**Cause:** My Git install still uses `master` as the default branch name for new repos. The workflows, the OIDC federated credential (`ref:refs/heads/main`) and the branch ruleset all expect `main`.
**Fix:** `git branch -M main`, then `git push -u origin main`.
**Prevention:** `git config --global init.defaultBranch main`, so new repos start on `main`.
**Proof:** _add screenshot_

# CloudFix Platform: the beginner's runbook

This runbook takes you from an empty folder to an Azure landing zone that deploys itself through GitHub Actions. Every stage explains **what** you are building, **why** a professional would do it that way, the **commands**, what you **should see**, the **mistakes I actually hit** and how I fixed them, and what to **film** and **document**.

Work through the stages in order. Each one builds on the last. Expect 1–3 hours per stage the first time.

## How to read the commands

- Commands are for **PowerShell on Windows**, run in the VS Code terminal from the repo folder (`C:\Users\<you>\cloudfix-platform`) unless a stage says otherwise.
- Lines starting with `#` are comments: they explain, they don't run.
- Text in angle brackets, like `<state account>`, is a **placeholder**. Replace the whole thing, brackets included, with your real value. PowerShell treats `<` as a special character, so leaving it in gives `The '<' operator is reserved for future use`.
- `$name = "value"` saves a value in a **variable** for later commands. Variables only last while that terminal window is open.
- If a command fails, read the **first** red error, not the last. Later errors are usually knock-on effects of the first one.

## The words you'll meet

| Word | Plain meaning |
|---|---|
| Terraform | A tool that builds cloud resources from text files (`.tf`). You describe what you want; it works out how to get there. |
| State | Terraform's memory: a file listing everything it built, so it knows what to change next time. |
| Landing zone | The foundation every app in a company sits on: networks, security rules, logging, permissions, budgets. |
| Resource group | A folder in Azure that holds related resources. |
| Pull request (PR) | A proposed change in GitHub that people and pipelines check before it joins the main code. |
| Pipeline / workflow | An automated list of steps GitHub runs for you, defined in `.github/workflows/*.yml`. |
| OIDC | A way for GitHub to sign in to Azure with a short-lived token instead of a stored password. |
| Managed identity | An Azure account for a program, not a person. Azure manages its credentials. |
| RBAC | Role-based access control: permissions given as roles (Reader, Contributor) on a scope (subscription, resource group, resource). |
| Azure Policy | Rules Azure checks on every request, like "no public IPs" or "only East US". |
| Drift | When what's in Azure no longer matches your code, usually because someone changed something by hand. |

---

## Stage 0 · Tools and sign-in

**Goal:** every tool installed and signed in, so later stages don't stop for setup.

**Why:** professionals script their setup, so a new laptop (or a new team member) is ready in minutes. Writing down tool versions also explains later "works on my machine" problems.

```powershell
winget install -e --id Microsoft.AzureCLI        # az: talks to Azure
winget install -e --id Hashicorp.Terraform        # terraform: builds infrastructure from code
winget install -e --id Git.Git                    # git: version control (also installs Git's own bash)
winget install -e --id GitHub.cli                 # gh: talks to GitHub from the terminal
winget install -e --id Docker.DockerDesktop       # docker: builds and runs the app container (Stage 10)
winget install -e --id Python.Python.3.12         # python: the app and the pre-commit tool
winget install -e --id TerraformLinters.tflint    # tflint: finds Terraform mistakes early
winget install -e --id OBSProject.OBSStudio       # OBS: screen recording
pip install pre-commit checkov                    # local checks and the security scanner

git config --global init.defaultBranch main       # new repos start on "main", not "master"
```

**Close and reopen VS Code** after installing, so the terminal picks up the new programs. Then sign in:

```powershell
az login                                           # opens a browser; pick your account
az account show --query "{name:name, user:user.name}" -o table
gh auth login                                      # GitHub.com → HTTPS → login with a web browser
```

**You should see:** your subscription name and account in the table, and `gh auth status` saying you're logged in.

**Check every tool:**

```powershell
az version; terraform -version; gh --version; tflint --version; pre-commit --version; docker --version
```

**If it goes wrong:**
- `'tflint' is not recognized`: the terminal was opened before the install. Close VS Code completely and reopen it.
- **Don't** "fix" PATH by reloading it from the system settings in one terminal. I did, and it put Windows' WSL `bash.exe` ahead of Git's bash, which broke the pre-commit hooks in Stage 4. If `(Get-Command bash).Source` doesn't say `C:\Program Files\Git\bin\bash.exe`, see Stage 4.

**Document:** a first entry in `docs/journal.md` (created in Stage 1): tool versions, subscription name, the region you'll use.

---

## Stage 1 · The repo and the docs skeleton

**Goal:** a GitHub repo with the full folder structure, templates for your docs, and the starter code.

**Why:** one repo holds the infrastructure, the app, the pipelines **and** the reasoning behind them. Reviewers and interviewers read `docs/` to see how you think, not just what you typed.

```powershell
cd $HOME
gh repo create cloudfix-platform --public --clone --description "Azure landing zone deployed only through GitHub Actions"
cd cloudfix-platform

# Unzip the starter (tested files) into the repo folder
Expand-Archive $HOME\Downloads\cloudfix-platform-starter.zip -DestinationPath . -Force

git add .
git commit -m "chore: starter skeleton, docs templates and workflows"
git branch -M main                                # make sure the branch is called main
git push -u origin main
```

**What's in the repo:**

| Folder | What it holds |
|---|---|
| `modules/` | Reusable Terraform building blocks: `network`, `monitoring`, `keyvault`, `policy`, `app` |
| `envs/dev`, `envs/prod` | The two environments. Same modules, different settings in `terraform.tfvars` |
| `app/` | A small Python API (FastAPI) with tests and a Dockerfile |
| `.github/workflows/` | Six pipelines: `whoami`, `terraform-pr`, `terraform-apply`, `app-ci-cd`, `drift`, `destroy` |
| `scripts/` | One-off setup scripts (Stages 2 and 3) and helpers for docs |
| `docs/` | `journal.md`, `troubleshooting.md`, `decisions/` (ADRs), `screenshots/`, `video/` |

**You should see:** `gh repo view --web` opens the repo with all the folders.

**If it goes wrong:**
- `error: src refspec main does not match any`: your local branch is called `master`. Run `git branch -M main` and push again. The pipelines and the Azure trust rules only work on `main`.
- **The first push will start pipelines that fail.** That's expected: Azure isn't set up yet (Stages 2–3). If GitHub Copilot offers a pull request that makes the deploy job "skip Azure when variables are missing", **close it**. A deployment pipeline should fail loudly when it's misconfigured, not turn green while deploying nothing.

**Film:** the repo tree in VS Code (30 s).
**Document:** journal entry with `.\scripts\new-journal-entry.ps1 -Step 1 -Title "repo and docs skeleton"`.

---

## Stage 2 · Remote state: Terraform's memory

**Goal:** an Azure Storage account that holds Terraform's state files, and `terraform init` connected to it.

**Why:** Terraform records everything it builds in a **state file**. If that file sits on your laptop, it can be lost, the pipeline can't see it, and two runs at once could overwrite each other. Professionals keep state in shared storage with locking. Three extra protections:
- **Shared keys disabled.** Nobody can use a storage account key, which is a long-lived password. Access goes through Entra ID (your Azure sign-in) instead.
- **Versioning on.** If the state gets corrupted, you can restore an older version.
- **Created by a script, not by Terraform.** The place that stores Terraform's memory can't be built by that same Terraform. This is the classic chicken-and-egg problem.

**Pick a region first.** Some subscriptions (student ones especially) can't create resources in every region. I asked for West Europe and Azure answered *"The selected region is currently not accepting new customers"*. East US worked.

```powershell
.\scripts\bootstrap-state.ps1 -Location eastus
```

The script prints a storage account name like `stcloudfixtf82571`. **Write it down**: you'll need it in Stage 3. It also writes the name into `envs\dev\backend.tf` and `envs\prod\backend.tf`.

If you use a region other than `westeurope`, set the same region in both `terraform.tfvars` files (`location` and `allowed_locations`):

```powershell
foreach ($f in 'envs\dev\terraform.tfvars','envs\prod\terraform.tfvars') {
  (Get-Content $f -Raw) -replace '"westeurope"','"eastus"' | Set-Content $f -NoNewline
}
```

Connect Terraform to the storage:

```powershell
cd envs\dev
terraform init                 # downloads providers and connects to the remote state
cd ..\..
az storage blob list --account-name <state account> -c tfstate --auth-mode login -o table
git add envs scripts
git commit -m "chore: state backend in eastus"
git push
```

**You should see:** `Successfully configured the backend "azurerm"!` and `Terraform has been successfully initialized!`. The blob list shows `dev.tfstate`, which is a small, almost empty file for now.

**If it goes wrong (all of these happened to me):**
- `RequestDisallowedByAzure ... not accepting new customers`: choose another region (`eastus`, `swedencentral`, `northeurope`).
- **The script said "State storage ready" after errors.** PowerShell does **not** stop when an external program like `az` fails, even with `$ErrorActionPreference = 'Stop'`. That setting only covers PowerShell's own commands. The fixed script checks `$LASTEXITCODE` after every `az` call. **Lesson: never trust the last line of a script. Check that the thing exists.**
- `terraform init`: `dial tcp: lookup <name>.blob.core.windows.net: no such host` means the storage account doesn't exist. Rerun the script with the same name: `.\scripts\bootstrap-state.ps1 -Location eastus -StorageAccount <name>`.
- `ResourceNotFound ... NativeCommandError` on a rerun: in Windows PowerShell 5.1, a normal "not found" answer from `az` became a fatal error. The fixed script handles it with a helper called `Get-AzOrNull`.
- `InvalidResourceGroupLocation`: the resource group already exists in another region. Delete it in the portal and rerun, or keep its region.

**Film:** the script running, the storage account in the portal (blur the subscription ID), `terraform init` succeeding (1 min).
**Document:** ADR 0001 (why state lives in Azure Storage with Entra ID and versioning), plus troubleshooting entries for every error you hit.

---

## Stage 3 · A pipeline with no passwords (OIDC)

**Goal:** GitHub Actions can sign in to Azure with **no stored secret**.

**Why:** the usual shortcut is a client secret pasted into GitHub. It lasts months, someone has to rotate it, and if it leaks anyone can use it. With **OIDC**, every run gets a short-lived token from GitHub that says "I'm repo X, branch Y". Azure checks it against trust rules and gives access for about an hour. Nothing is stored, nothing to rotate, nothing to leak.

What the script creates:
1. A **managed identity** `id-github-cloudfix` in `rg-cloudfix-cicd`: the account the pipeline acts as.
2. Four **federated credentials** (trust rules): the `main` branch, pull requests, the `dev` environment, the `prod` environment. Anything else, like a fork, is refused.
3. **Roles, least privilege:** Contributor (build resources), Resource Policy Contributor (assign policies), Role Based Access Control Administrator (grant Key Vault access), and Storage Blob Data Contributor on the state account only.
4. Three GitHub **variables** (client, tenant and subscription IDs). These are IDs, not passwords.
5. The `dev` and `prod` **environments**. Prod needs your approval.

First set an `alert_email` in both `terraform.tfvars` files. Your repo is public, so use an address you don't mind people seeing.

```powershell
.\scripts\bootstrap-oidc.ps1 -Repo <your-github-user>/cloudfix-platform -StateAccount <state account>
git add envs ; git commit -m "chore: pipeline identity and alert email" ; git push

gh workflow run whoami
Start-Sleep 5; gh run watch                        # press Enter to pick the run
```

**Check it:**

```powershell
az identity federated-credential list -g rg-cloudfix-cicd --identity-name id-github-cloudfix --query "[].subject" -o tsv
gh variable list
gh api repos/<your-github-user>/cloudfix-platform/environments --jq ".environments[].name"
```

**You should see:** `whoami` green, printing your subscription and a user type of `servicePrincipal`. That's the pipeline signed in, with no secret anywhere.

**If it goes wrong:**
- `AADSTS700213: No matching federated identity record found for presented assertion subject 'repo:<user>@<number>/cloudfix-platform@<number>:ref:refs/heads/main'`: GitHub repos created after 15 July 2026 send an **immutable** subject, with the owner ID and repo ID added. The trust rule must match it exactly. The current script builds that format. Rerun it, wait a minute, then rerun `whoami`. **Debugging tip: OIDC errors print the exact subject GitHub sent. Compare it character by character with what Azure trusts.**
- A role assignment error: your account must be **Owner** (or User Access Administrator) on the subscription to grant roles.

**Film:** the script output, the trust rules in the portal, the empty Secrets page next to the three Variables, the green `whoami` run (blur IDs) (1.5 min).
**Document:** ADR 0002 (OIDC with a managed identity); screenshots `03-federated-credentials.png` and `03-whoami-green.png`.

---

## Stage 4 · Local checks before every commit

**Goal:** formatting, validation and linting run automatically every time you commit.

**Why:** catching a mistake on your laptop takes seconds. Catching it in a pipeline takes minutes. Catching it in production takes hours. This is "shift left": move checks as early as possible.

```powershell
pre-commit install                    # switches the hooks on for this repo
pre-commit run --all-files            # first run downloads the hooks (a minute or two)
```

**You should see:** a list of hooks, each `Passed` or `Skipped`. A line marked `Failed` with "files were modified by this hook" means it fixed something for you, like a missing newline. Add the changes and commit again.

**Prove it works:** break the formatting on purpose and try to commit.

```powershell
$f = 'envs\dev\main.tf'; $t = Get-Content $f -Raw; $i = $t.IndexOf(' = ')
$t.Remove($i, 3).Insert($i, '      =      ') | Set-Content $f -NoNewline
git commit -am "test"                 # should be BLOCKED: "Terraform fmt ... Failed"
git diff envs\dev\main.tf             # empty: the hook already fixed the spacing
git restore envs\dev\main.tf
```

**If it goes wrong:**
- `tflint: command not found` in a hook: open a fresh terminal, or close and reopen VS Code.
- `WSL ... execvpe(/bin/bash) failed: No such file or directory`: the hooks are running Windows' **WSL** bash, which has no Linux behind it, instead of **Git's** bash. Fix it for this terminal, then permanently:
  ```powershell
  $env:Path = "C:\Program Files\Git\bin;" + $env:Path
  $user = [Environment]::GetEnvironmentVariable('Path','User')
  [Environment]::SetEnvironmentVariable('Path', "C:\Program Files\Git\bin;$user", 'User')
  (Get-Command bash).Source           # must be C:\Program Files\Git\bin\bash.exe
  ```
- A commit prints nothing and doesn't happen: a hook crashed without explaining. Run `pre-commit run --files <file>` to see the real error.

**Film:** the blocked commit (30 s).
**Document:** journal entry, plus troubleshooting entries for anything above.

---

## Stage 5 · The first real deployment, through a pull request

**Goal:** lock `main`, then deploy the landing zone through a pull request: checks, a plan, a merge, and an automatic deploy to dev.

**Why:** in a real team nobody runs `terraform apply` from their laptop. Every change is reviewed and checked, the plan shows what will happen **before** it happens, and the pipeline does the deploy with a record of who changed what.

**1. Lock the main branch.** The ruleset requires a pull request and three passing checks (`checks`, `plan (dev)`, `plan (prod)`). Nobody can bypass it, you included.

```powershell
gh api --method POST repos/<your-github-user>/cloudfix-platform/rulesets --input scripts/branch-ruleset.json
```

**2. Make a change on a branch and open a pull request.** A branch is your own copy of the code to work on.

```powershell
git switch -c feat/landing-zone
$f = 'envs\dev\main.tf'
"# Dev landing zone, deployed through a pull request`n" + (Get-Content $f -Raw) | Set-Content $f -NoNewline
git commit -am "feat: first landing zone deployment"
git push -u origin feat/landing-zone
gh pr create --fill
gh pr checks --watch
```

**What the pipeline does:** `checks` runs fmt, validate, tflint and **checkov** (security scanning). Then `plan (dev)` and `plan (prod)` sign in with OIDC and post the plan as a comment on the pull request. Open it with `gh pr view --web` and read **Full plan**.

**You should see:** all checks green, and a comment like `Plan: 25 to add, 0 to change, 0 to destroy.` **"0 to destroy" is the line reviewers check first.**

**3. Merge, and watch dev deploy.**

```powershell
gh pr merge --squash --delete-branch
git switch main ; git pull
gh run watch                                     # pick the terraform-apply run
```

`terraform-apply` deploys **dev** (3–5 minutes), then pauses **prod** for approval (Stage 6).

**If it goes wrong:**
- `could not find any commits between origin/main and <branch>`: your branch has no changes. Edit a file and commit before you push.
- **Never cancel a run while a job is applying.** I cancelled while dev was still building. Azure finished creating three resources after Terraform was killed, so they existed in Azure but not in the state. The rerun failed with `RoleAssignmentExists` and `a resource with the ID ... already exists`. The fix is `terraform import`, which hands an existing resource to Terraform without recreating it:
  ```powershell
  cd envs\dev
  $sub = az account show --query id -o tsv; $env:ARM_SUBSCRIPTION_ID = $sub
  terraform init
  terraform import <address from the error> "<Azure resource ID from the error>"
  terraform plan                                  # must show 0 to destroy before you continue
  cd ..\..
  gh run rerun <run id>
  ```
  Use the address after `with` and the ID from the error message. For a role assignment, use the ID the error prints.
- The state is locked (`state blob is already locked`): check with `az storage blob show --account-name <state account> -c tfstate -n dev.tfstate --auth-mode login --query properties.lease.state -o tsv`. If it says `leased` and nothing is running, release it with `az storage blob lease break ...`.

**Film:** the pull request, the checks, the plan comment, the merge, dev deploying (2 min).
**Document:** ADR 0003 (scan every pull request); screenshots `05-plan-comment.png` and `05-dev-apply-green.png`; the import story in troubleshooting.

---

## Stage 6 · The approval gate, and proving the guardrails block bad changes

**Goal:** show that prod waits for a human, that insecure code can't be merged, and that nobody can push straight to `main`.

**Why:** controls only count if you've seen them work. Proving the failure cases is what turns "I set up a pipeline" into "I built guardrails".

**1. Prod waits for approval.** After dev finishes, the run shows **prod: Waiting for review**. Take the screenshot. Then approve it (Actions → the run → **Review deployments** → prod → **Approve**), or cancel it to save credit. Cancelling is safe **only while it's waiting**:

```powershell
gh run list --workflow terraform-apply --limit 1
gh run cancel <run id>
```

**2. The scanner blocks insecure code.** Add a storage account that's open to the internet and open a pull request:

```powershell
git switch main; git pull; git switch -c test/checkov-fail
@'

resource "azurerm_storage_account" "bad" {
  name                          = "stcloudfixbad${random_string.suffix.result}"
  resource_group_name           = azurerm_resource_group.workload.name
  location                      = var.location
  account_tier                  = "Standard"
  account_replication_type      = "LRS"
  public_network_access_enabled = true
  tags                          = local.tags
}
'@ | Add-Content envs\dev\main.tf
git commit -am "test: insecure storage account"
git push -u origin test/checkov-fail
gh pr create --fill
gh pr checks --watch
```

**You should see:** `checks` fails, with checkov listing findings such as `CKV_AZURE_59: Ensure that Storage accounts disallow public access`. The plans are skipped and **Squash and merge** is greyed out. My run: 58 passed, 11 failed, all on that one resource. Local hooks pass, because they check formatting, not security. That's the point: fast checks locally, security scanning in the pipeline.

Throw the test away:

```powershell
gh pr close --delete-branch
git switch main
```

**3. A direct push is refused.**

```powershell
git commit --allow-empty -m "test: direct push" --no-verify
git push origin main              # REFUSED: "Changes must be made through a pull request"
git reset --hard origin/main      # removes the test commit
```

**Film:** prod waiting, the red checkov results, the grey merge button, the refused push (2 min).
**Document:** ADR 0004 (prod waits for approval); screenshots `06-approval-waiting.png`, `05-merge-blocked.png`, `06-push-refused.png`.

---

## Stage 7 · Prove the network

**Goal:** confirm the hub-and-spoke network and its firewall rules are what the code says.

**Why:** "deployed" isn't the same as "working". Checking from the CLI and the portal also teaches you where to look when something breaks.

**What you built:** a **hub** network (`vnet-hub-dev`, 10.0.0.0/16) for shared services, a **spoke** (`vnet-spoke-app-dev`, 10.1.0.0/16) for the app, **peering** in both directions so they talk privately, and **NSGs** (firewall rules) on each subnet. Peering has to be created on both sides, and the address ranges must not overlap.

```powershell
$rg = "rg-cloudfix-dev"
az network vnet list -g $rg --query "[].{name:name, addressSpace:addressSpace.addressPrefixes[0]}" -o table
az network vnet peering list -g $rg --vnet-name vnet-hub-dev --query "[].{name:name, state:peeringState, sync:peeringSyncLevel}" -o table
az network vnet peering list -g $rg --vnet-name vnet-spoke-app-dev --query "[].{name:name, state:peeringState, sync:peeringSyncLevel}" -o table
az network nsg rule list -g $rg --nsg-name nsg-apps-dev --query "[].{priority:priority, name:name, access:access, port:destinationPortRanges[0], from:sourceAddressPrefix}" -o table
```

**You should see:** both peerings **Connected** and **FullyInSync**. The app NSG has `allow-https-in` (priority 100, port 443) and `deny-internet-in` (priority 4000). Rules are checked lowest number first, so HTTPS gets in and everything else from the internet is blocked. That's **default deny**.

**If it goes wrong:** a peering showing **Initiated** means only one side exists. Check that both peering resources are in the plan.

**Film:** both peerings in the portal (vnet → **Peerings**) and the NSG rules (1 min).
**Document:** ADR 0005 (hub-and-spoke without Azure Firewall); screenshot `07-peering.png`.

---

## Stage 8 · Prove Key Vault and the audit log

**Goal:** show that even the subscription owner can't read secrets without a role, and that every attempt is logged.

**Why:** with the **RBAC** model, managing a vault and reading what's inside it are separate permissions. Only the pipeline identity has *Key Vault Secrets Officer*. The audit log shows who tried to read what, which is the first thing a security team asks for after an incident.

```powershell
$kv = az keyvault list -g $rg --query "[0].name" -o tsv
$kvId = az keyvault show -n $kv --query id -o tsv
az role assignment list --scope $kvId --query "[].{role:roleDefinitionName, type:principalType}" -o table
az keyvault secret list --vault-name $kv -o table       # should FAIL: Forbidden
```

**You should see:** `(Forbidden) Caller is not authorized to perform action on resource` with `ForbiddenByRbac`. **This failure is the success.**

Logs take 5–15 minutes to arrive. Do Stage 9, then come back:

```powershell
$ws = az monitor log-analytics workspace show -g $rg -n log-cloudfix-dev --query customerId -o tsv
az monitor log-analytics query -w $ws --analytics-query "AzureDiagnostics | where ResourceProvider == 'MICROSOFT.KEYVAULT' | project TimeGenerated, OperationName, ResultSignature, httpStatusCode_d | order by TimeGenerated desc | take 20" -o table
```

**You should see:** your `SecretList` attempt with `Forbidden` and `403`. The query language is **KQL**: `AzureDiagnostics` is the table, `where` filters, `project` picks columns, `take` limits rows.

**Film:** the Forbidden error and the log rows (blur IP addresses and IDs) (1 min).
**Document:** ADR 0006 (Key Vault lab trade-offs); screenshots `08-kv-forbidden.png`, `08-kv-logs.png`.

---

## Stage 9 · Prove the policies

**Goal:** show Azure refusing requests that break your rules, and accepting one that follows them.

**Why:** checkov checks code in pull requests, but someone can skip the pipeline and click in the portal. **Azure Policy** is checked by Azure on every request, from any tool. Two layers that each catch what the other can't is called **defence in depth**.

| Policy | Scope | Rule |
|---|---|---|
| Allowed locations | Subscription | Only East US |
| Deny public IP | rg-cloudfix-dev | No public IP addresses |
| Require owner tag | rg-cloudfix-dev | Every resource needs an `owner` tag |

```powershell
az network public-ip create -g $rg -n pip-test -l eastus --sku Standard --tags owner=test   # FAIL: public IP
az network nsg create -g $rg -n nsg-test-region -l westus --tags owner=test                 # FAIL: region
az network nsg create -g $rg -n nsg-test-notag -l eastus                                    # FAIL: no tag
az network nsg create -g $rg -n nsg-test-ok -l eastus --tags owner=you                      # SUCCEEDS
az network nsg delete -g $rg -n nsg-test-ok                                                 # clean up
az consumption budget list --query "[].{name:name, amount:amount}" -o table
```

**You should see:** three `RequestDisallowedByPolicy` errors. The public IP error shows your own message: *"Public IPs are not allowed in the CloudFix workload."* Then one `Succeeded`, and the budget `budget-cloudfix-dev`.

**Why delete the test NSG:** it was made by hand, so it isn't in your code. Leaving it creates **drift** (Stage 12 catches exactly this). Always clean up test resources.

**If it goes wrong:** a request that should fail succeeds instead. Policy assignments can take up to 30 minutes to start working. Wait, delete what was created, and try again.

**Film:** the three refusals and the one success (1 min).
**Document:** journal entry; screenshot `09-policy-denied.png`. **Blur subscription IDs** in policy errors: they're printed in full.

---

## Stage 10 · The app, locally

**Goal:** run the app's tests and the container on your PC.

**Why:** if it doesn't work locally, it won't work in the cloud, and local runs are free and fast. The app has two endpoints: `/health` (is it up?) and `/info` (version, environment, and whether the Key Vault secret arrived, never its value).

```powershell
cd app
python -m venv .venv                          # a private Python environment for this app
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt -r requirements-dev.txt
pytest -q                                     # 3 passed
docker build -t cloudfix-api .                # build the container image
docker run --rm -p 8000:8000 cloudfix-api     # run it; leave this terminal open
```

In a second terminal:

```powershell
Invoke-RestMethod http://localhost:8000/health
Invoke-RestMethod http://localhost:8000/info
```

**You should see:** `3 passed`, then `status: ok` and the app info. Stop the container with `Ctrl+C`, then run `deactivate; cd ..`.

**If it goes wrong:** `Activate.ps1 cannot be loaded because running scripts is disabled` means PowerShell's execution policy is blocking it. Run `Set-ExecutionPolicy -Scope Process RemoteSigned` and try again.

**Film:** tests passing, the container running, `/health` in the browser (1 min).
**Document:** journal entry; screenshot `10-pytest.png`.

---

## Stage 11 · Ship the app to Azure Container Apps

**Goal:** the app runs in Azure, and a code change goes live through the pipeline with no manual steps.

**Why:** **Container Apps** runs containers without you managing servers or Kubernetes. It scales to zero when idle, which is cheap for a lab. The app reads its secret from Key Vault with its own managed identity, so no secret ever appears in the pipeline.

1. **Publish the first image.** Any change under `app/` merged to `main` runs `app-ci-cd`. It tests the app, builds the image and pushes it to GitHub's container registry (GHCR). It skips the rollout because the app doesn't exist yet.
   ```powershell
   git switch -c feat/app
   Add-Content app\src\main.py "`n# first image"
   git commit -am "feat: first app image"; git push -u origin feat/app
   gh pr create --fill; gh pr checks --watch; gh pr merge --squash --delete-branch
   git switch main; git pull
   ```
2. **Make the image public:** GitHub profile → **Packages** → `cloudfix-api` → **Package settings** → **Change visibility** → **Public**.
3. **Remove old guardrails first:** if an earlier lab left a **subscription-wide** "deny public IP" policy or a Function App that deletes public IPs, remove them now. Container Apps needs a public IP in its own managed resource group. This project's policy only covers `rg-cloudfix-dev`.
4. **Deploy the app infrastructure:** in `envs\dev\terraform.tfvars` set `deploy_app = true`, then open a pull request, merge, and approve as in Stage 5. Creating the Container Apps environment takes several minutes.
5. **Watch a change go live:** change `APP_VERSION = "0.2.0"` in `app/src/main.py`, open a pull request and merge.

```powershell
$fqdn = az containerapp show -n ca-cloudfix-api-dev -g rg-cloudfix-dev --query properties.configuration.ingress.fqdn -o tsv
Invoke-RestMethod "https://$fqdn/info"          # version 0.2.0, secret_loaded: True
az containerapp revision list -n ca-cloudfix-api-dev -g rg-cloudfix-dev --query "[].{name:name, active:properties.active}" -o table
```

**You should see:** the new version in `/info`, `secret_loaded: True`, and a new active revision.

**Film:** the version-change pull request, the pipeline, the new revision, `/info` (2 min).
**Document:** ADR 0007 (Container Apps, not App Service or AKS) and ADR 0008 (the app pipeline owns the image tag: `ignore_changes`).

---

## Stage 12 · Drift detection

**Goal:** a daily pipeline that notices when Azure no longer matches the code, and opens a GitHub issue.

**Why:** someone will eventually "just quickly fix something" in the portal. Drift detection turns that silent change into a visible issue. `terraform plan -detailed-exitcode` returns exit code 2 when there are differences, which the workflow turns into an issue.

```powershell
gh label create drift --color B60205 --description "Azure differs from the code"

# One deliberate manual change: a harmless extra NSG rule
az network nsg rule create -g rg-cloudfix-dev --nsg-name nsg-shared-dev -n manual-change `
  --priority 200 --access Allow --protocol Tcp --destination-port-ranges 3389 --source-address-prefixes 10.0.0.0/8

gh workflow run drift; Start-Sleep 5; gh run watch
gh issue list --label drift                     # an issue naming the rule

# Fix it the right way: re-apply the code, which removes the manual rule
gh workflow run terraform-apply; Start-Sleep 5; gh run watch
az network nsg rule list -g rg-cloudfix-dev --nsg-name nsg-shared-dev -o table    # manual-change is gone
gh issue close <number> --comment "Restored by terraform-apply"
```

**Film:** the manual change, the drift issue, the fix (1.5 min).
**Document:** ADR 0009 (daily drift detection); screenshot `12-drift-issue.png`.

---

## Stage 13 · Cost in every pull request

**Goal:** every Terraform pull request shows what the change will cost per month.

**Why:** cloud bills come from code. Seeing "+€14/month" next to the plan makes cost part of the review, not a surprise at the end of the month.

```powershell
# Install Infracost (https://www.infracost.io/docs/), then:
infracost auth login
infracost configure get api_key
gh secret set INFRACOST_API_KEY            # paste the key when asked; this is the project's only real secret
```

**You should see:** on the next pull request that changes Terraform, a cost comment next to the plan.

**Film:** the cost comment (30 s).
**Document:** screenshot `13-infracost.png`.

---

## Stage 14 · Tear down and rebuild

**Goal:** destroy dev with one command and rebuild it with another, and time the rebuild.

**Why:** if you can rebuild everything from code in minutes, you can delete it whenever you're not using it and stop paying. That's also the real test of infrastructure as code.

```powershell
gh workflow run destroy -f env=dev -f confirm=dev; Start-Sleep 5; gh run watch
az group list --query "[?starts_with(name,'rg-cloudfix')].name" -o tsv     # only tfstate and cicd remain

$start = Get-Date
gh workflow run terraform-apply; Start-Sleep 5; gh run watch
"Rebuild took {0:N1} minutes" -f ((Get-Date) - $start).TotalMinutes
```

**You should see:** the workload resource groups gone, then back, and a rebuild time to quote in your README.

**Film:** destroy, then rebuild with the timer (speed it up in the edit).
**Document:** the measured rebuild time in the README.

---

## Stage 15 · The README and publishing

**Goal:** a README that a recruiter understands in 30 seconds and an engineer trusts after 5 minutes.

1. Fill in `README.md` from `docs/`. Every section of the template says where its content comes from. Only claim what's committed and working, and say clearly that it's a lab.
2. Add topics and pin the repo on your GitHub profile:
   ```powershell
   gh repo edit --add-topic terraform,azure,github-actions,devops,iac,oidc,azure-policy,container-apps
   ```
3. Add the workflow badges at the top of the README.
4. **Blur subscription IDs, tenant IDs, client IDs, emails and IP addresses** in every screenshot before you commit it. Error messages print them in full.
5. Post on LinkedIn: the problem, what you built, one decision and why, one thing that went wrong and how you fixed it, and the link.

---

## Before you call it done

- [ ] Every stage has a journal entry with proof (screenshots or clips)
- [ ] ADRs 0001–0009 written in your own words
- [ ] Troubleshooting has the real problems you hit, each with cause, fix and prevention
- [ ] No secrets, keys or unblurred IDs anywhere in the repo
- [ ] Dev destroyed when you're not using it

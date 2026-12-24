# CloudFix Platform: stage-by-stage walkthrough

Every command you need, in order. Commands are PowerShell (Windows); bash versions of the scripts are in `scripts/*.sh`.
After each stage: run the **Verify** commands, record the **Film** clips (see `docs/video/notes-template.txt`),
and write the **Document** items. Replace `adibamba` with your GitHub username if it differs.

> If PowerShell refuses to run the scripts: `Set-ExecutionPolicy -Scope CurrentUser RemoteSigned` (once).

---

## Stage 0 · Tools and sign-in

```powershell
winget install -e --id Microsoft.AzureCLI
winget install -e --id Hashicorp.Terraform
winget install -e --id Git.Git
winget install -e --id GitHub.cli
winget install -e --id Docker.DockerDesktop
winget install -e --id Python.Python.3.12
winget install -e --id OBSProject.OBSStudio
pip install pre-commit checkov
# tflint (optional locally, CI runs it anyway): winget search tflint

az login
az account show --query "{name:name, id:id, tenant:tenantId}" -o table
gh auth login
```

**Verify:** `az version`, `terraform -version`, `gh auth status`, `docker run hello-world`, `pre-commit --version`.
**Document:** first entry in `docs/journal.md`: tool versions, subscription name, region you'll use.

---

## Stage 1 · Repo and docs skeleton

Start a new repo. Keep your old landing-zone repo as "v1" and link to it from the README.

```powershell
mkdir $HOME\projects -Force; cd $HOME\projects
gh repo create cloudfix-platform --public --clone --description "Azure landing zone deployed only through GitHub Actions (Terraform, OIDC, policy, Container Apps)"
cd cloudfix-platform

# Option A: unzip the starter (all files, already tested)
Expand-Archive $HOME\Downloads\cloudfix-platform-starter.zip -DestinationPath . -Force
# Option B: build the empty skeleton yourself
# .\scripts\create-skeleton.ps1

pre-commit install
git add .
git commit -m "chore: starter skeleton, docs templates and workflows"
git push -u origin main

.\scripts\new-journal-entry.ps1 -Step 1 -Title "repo and docs skeleton"
```

> **Old landing zone:** if its subscription-wide "deny public IP" policy or the Function App that deletes public IPs is still deployed, remove it before Stage 11 (`terraform destroy` in the old repo). Container Apps needs a public IP in its own managed resource group, and the old guardrail would block it. This repo applies that policy to the workload resource group only (see `modules/policy`).

**Verify:** `gh repo view --web` shows the folders; `.github/workflows` has six files.
**Film:** repo tree in VS Code (30 s).
**Document:** journal entry; screenshot `01-repo-tree.png`.

---

## Stage 2 · Remote state

```powershell
.\scripts\bootstrap-state.ps1 -Location westeurope
# note the storage account name it prints, e.g. stcloudfixtf12345

cd envs\dev
terraform init
terraform validate
cd ..\..
git add envs ; git commit -m "chore: point backends at the state account" ; git push
.\scripts\new-adr.ps1 -Title "State in Azure Storage with Entra ID auth and versioning"
```

**Verify:**
```powershell
az storage blob list --account-name <state account> -c tfstate --auth-mode login -o table
```
(The list stays empty until the first apply in Stage 6; that's expected.)
**Film:** running the script; the storage account in the portal (1 min).
**Document:** fill in ADR 0001; screenshot `02-state-account.png`.

---

## Stage 3 · OIDC identity for GitHub Actions

Open `envs\dev\terraform.tfvars` and `envs\prod\terraform.tfvars` and set `alert_email`. Then:

```powershell
.\scripts\bootstrap-oidc.ps1 -Repo adibamba/cloudfix-platform -StateAccount <state account>
git add envs ; git commit -m "chore: pipeline identity and alert email" ; git push

gh workflow run whoami
Start-Sleep 5; gh run watch
.\scripts\new-adr.ps1 -Title "OIDC with a managed identity, not a client secret"
```

**Verify:**
```powershell
az identity federated-credential list -g rg-cloudfix-cicd --identity-name id-github-cloudfix --query "[].subject" -o tsv
gh variable list
gh api repos/adibamba/cloudfix-platform/environments --jq ".environments[].name"
```
The `whoami` run must be green and print the identity as a service principal.
**Film:** federated credentials in the portal (blur IDs); the green run (1 min).
**Document:** ADR 0002; screenshots `03-federated-credentials.png`, `03-whoami-green.png`.

---

## Stage 4 · Local checks

```powershell
pre-commit run --all-files
```

Try it fail: add two spaces in front of a line in `envs\dev\main.tf`, `git commit -am "test"`; pre-commit fixes the formatting and stops the commit. `git commit -am "test"` again succeeds. Undo with `git reset --soft HEAD~1` if you don't want that commit.

**Film:** the blocked commit (30 s).
**Document:** journal entry.

---

## Stage 5 + 6 · Pull request flow, approval gate, branch protection

Turn on branch protection first (the ruleset requires `checks`, `plan (dev)` and `plan (prod)`):

```powershell
gh api --method POST repos/adibamba/cloudfix-platform/rulesets --input scripts/branch-ruleset.json
```

The first real deployment, through a pull request:

```powershell
git switch -c feat/landing-zone
# make any small change, e.g. add a comment to envs\dev\main.tf
git commit -am "feat: first landing zone deployment"
git push -u origin feat/landing-zone
gh pr create --fill
gh pr checks --watch           # checks -> plan (dev) + plan (prod) -> plan comments appear on the PR
gh pr merge --squash --delete-branch
gh run watch                   # terraform-apply: dev runs, prod waits
```

Approve prod: GitHub, then **Actions**, then the waiting run, then **Review deployments**, then **Approve**. Or leave it pending to save credit, and cancel it with `gh run cancel <id>`.

Make checkov fail on purpose (great footage):

```powershell
git switch main; git pull; git switch -c test/checkov-fail
# add to envs\dev\main.tf:
#   resource "azurerm_storage_account" "bad" {
#     name = "stcloudfixbad${random_string.suffix.result}"
#     resource_group_name = azurerm_resource_group.workload.name
#     location = var.location
#     account_tier = "Standard"
#     account_replication_type = "LRS"
#     public_network_access_enabled = true
#     tags = local.tags
#   }
git commit -am "test: insecure storage account"; git push -u origin test/checkov-fail; gh pr create --fill
gh pr checks --watch           # 'checks' fails, merge is blocked
gh pr close --delete-branch
```

**Verify:** `git push origin main` directly is refused; `az group list --query "[?starts_with(name,'rg-cloudfix')].name" -o tsv` shows `rg-cloudfix-dev`.
**Film:** PR, checks, plan comment, failure, merge, approval waiting (4 min). **This is video 1.**
**Document:** ADR 0003 (scan IaC on every PR), ADR 0004 (approval gate for prod); screenshots `05-plan-comment.png`, `05-checkov-fail.png`, `06-approval-waiting.png`, `06-push-refused.png`.

---

## Stage 7–9 · Landing zone checks (network, Key Vault, policy, budget)

The first apply already built everything in `modules/` except the app. Now prove each part.

```powershell
# Network: both peerings Connected
az network vnet peering list -g rg-cloudfix-dev --vnet-name vnet-hub-dev --query "[].{name:name, state:peeringState}" -o table
az network vnet peering list -g rg-cloudfix-dev --vnet-name vnet-spoke-app-dev --query "[].{name:name, state:peeringState}" -o table

# NSG rules
az network nsg rule list -g rg-cloudfix-dev --nsg-name nsg-apps-dev -o table

# Key Vault audit logs in Log Analytics (allow ~15 min after the first apply)
$ws = az monitor log-analytics workspace show -g rg-cloudfix-dev -n log-cloudfix-dev --query customerId -o tsv
az monitor log-analytics query -w $ws --analytics-query "AzureDiagnostics | where ResourceProvider == 'MICROSOFT.KEYVAULT' | project TimeGenerated, OperationName, ResultType | take 20" -o table

# Policy: these must FAIL with RequestDisallowedByPolicy (allow up to 30 min after assignment)
az network public-ip create -g rg-cloudfix-dev -n pip-test -l eastus --sku Standard --tags owner=test   # denied: public IP
az network nsg create -g rg-cloudfix-dev -n nsg-test-region -l westus --tags owner=test                   # denied: wrong region
az network nsg create -g rg-cloudfix-dev -n nsg-test-notag -l eastus                                      # denied: no owner tag
az network nsg create -g rg-cloudfix-dev -n nsg-test-ok -l eastus --tags owner=you                        # allowed
az network nsg delete -g rg-cloudfix-dev -n nsg-test-ok                                                   # clean up (avoid drift)

# Budget (if your subscription type supports budgets)
az consumption budget list -o table
```

If the budget failed to create, set `enable_budget = false` in `envs\dev\terraform.tfvars` through a PR, create the alert by hand in Cost Management, and write it in `docs/troubleshooting.md`.

**Film:** peerings, then the two refused commands (2 min). **This is the core of video 2.**
**Document:** ADR 0005 (hub-spoke without Azure Firewall), ADR 0006 (Key Vault public endpoint and no purge protection in the lab); screenshots `07-peering.png`, `08-kv-logs.png`, `09-policy-denied.png`; export the architecture diagram to `docs/architecture.png`.

---

## Stage 10 · The app, locally

```powershell
cd app
python -m venv .venv
.\.venv\Scripts\Activate.ps1
pip install -r requirements.txt -r requirements-dev.txt
pytest -q                                  # 3 passed
docker build -t cloudfix-api .
docker run --rm -p 8000:8000 cloudfix-api  # leave running, open a second terminal:
Invoke-RestMethod http://localhost:8000/health
Invoke-RestMethod http://localhost:8000/info
deactivate; cd ..
```

**Film:** tests passing, container running, `/health` in the browser (1 min).
**Document:** journal entry; screenshot `10-pytest.png`.

---

## Stage 11 · Ship the app

1. **Publish the first image.** Any change under `app/` merged to `main` runs `app-ci-cd`; the image is pushed and the rollout is skipped (the app doesn't exist yet).
   ```powershell
   git switch -c feat/app; git commit --allow-empty -m "feat: first app image"; git push -u origin feat/app
   gh pr create --fill; gh pr checks --watch; gh pr merge --squash --delete-branch
   ```
   (An empty commit doesn't touch `app/`. If the workflow doesn't start, edit `app/src/main.py` instead, e.g. a comment.)
2. **Make the package public:** GitHub profile, then **Packages**, then `cloudfix-api`, then **Package settings**, then **Change visibility** to **Public**. Then, in the same settings, connect it to the `cloudfix-platform` repo.
3. **Deploy the app infrastructure:** in `envs\dev\terraform.tfvars` set `deploy_app = true` and `app_image = "ghcr.io/adibamba/cloudfix-api:latest"`, then PR, merge, and approve as in Stage 5. Creating the Container Apps environment takes several minutes.
4. **Watch a change go live:** change `APP_VERSION = "0.2.0"` in `app/src/main.py`, then PR and merge.

```powershell
az containerapp show -n ca-cloudfix-api-dev -g rg-cloudfix-dev --query properties.configuration.ingress.fqdn -o tsv
Invoke-RestMethod https://<fqdn>/info            # version 0.2.0, secret_loaded: True
az containerapp revision list -n ca-cloudfix-api-dev -g rg-cloudfix-dev --query "[].{name:name, active:properties.active, created:properties.createdTime}" -o table
```

**Film:** version change PR, pipeline, new revision, `/info` (2 min). **This is the core of video 3.**
**Document:** ADR 0007 (Container Apps, not App Service or AKS), ADR 0008 (image owned by the app pipeline: `ignore_changes`); a 30-second GIF for the README.

---

## Stage 12 · Drift detection

```powershell
gh label create drift --color B60205 --description "Azure differs from the code"

# The one deliberate manual change: an extra NSG rule (private source range, so it's harmless)
az network nsg rule create -g rg-cloudfix-dev --nsg-name nsg-shared-dev -n manual-change `
  --priority 200 --access Allow --protocol Tcp --destination-port-ranges 3389 --source-address-prefixes 10.0.0.0/8

gh workflow run drift; Start-Sleep 5; gh run watch
gh issue list --label drift                        # the issue lists the rule

# Fix it the right way: re-apply the code (approve or cancel the prod job)
gh workflow run terraform-apply; Start-Sleep 5; gh run watch
az network nsg rule list -g rg-cloudfix-dev --nsg-name nsg-shared-dev -o table   # manual-change is gone
gh issue close <number> --comment "Restored by terraform-apply run <link>"
```

**Film:** the portal/CLI change, the drift run, the issue, the fix (1.5 min).
**Document:** ADR 0009; screenshot `12-drift-issue.png`; this is a real troubleshooting story: write it up.

---

## Stage 13 · Cost comments and alerts

```powershell
# Infracost: free key (install from https://www.infracost.io/docs/ first)
infracost auth login
infracost configure get api_key
gh secret set INFRACOST_API_KEY            # paste the key when asked; never commit it

# Alert rule and action group exist?
az monitor metrics alert list -g rg-cloudfix-dev -o table
az monitor action-group list -g rg-cloudfix-dev -o table
```

Open any PR that changes Terraform: a cost comment appears beside the plan.
**Film:** the cost comment (30 s).
**Document:** screenshot `13-infracost.png`.

---

## Stage 14 · Teardown and rebuild

```powershell
gh workflow run destroy -f env=dev -f confirm=dev; Start-Sleep 5; gh run watch
az group list --query "[?starts_with(name,'rg-cloudfix')].name" -o tsv     # only tfstate and cicd remain

$start = Get-Date
gh workflow run terraform-apply; Start-Sleep 5; gh run watch
"Rebuild took {0:N1} minutes" -f ((Get-Date) - $start).TotalMinutes
```

Destroy dev whenever you stop working for a few days; rebuild takes one command.
**Film:** destroy, rebuild with the timer (speed it up in the edit).
**Document:** the measured rebuild time goes in the README summary.

---

## Stage 15 · README and publishing

1. Fill in `README.md` from `docs/` (the template is already there; every section says where its content comes from).
2. Polish the repo:
   ```powershell
   gh repo edit --add-topic terraform,azure,github-actions,devops,iac,oidc,azure-policy,container-apps
   ```
   Then pin the repo on your GitHub profile.
3. Add the workflow badges at the top of the README:
   `![terraform-apply](https://github.com/adibamba/cloudfix-platform/actions/workflows/terraform-apply.yml/badge.svg)`
4. Blur subscription IDs, tenant IDs and emails in every screenshot before committing it.
5. LinkedIn post and LinkedIn Projects entry (problem, what you built, one decision, the result).

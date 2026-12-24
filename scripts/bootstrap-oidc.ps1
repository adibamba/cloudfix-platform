<#
.SYNOPSIS
  Step 3: creates the managed identity GitHub Actions signs in as (OIDC, no secret),
  trusts this repo's main branch, pull requests and the dev/prod environments,
  grants least-privilege roles, and sets the GitHub variables and environments.
  Run once, from the repo root, after bootstrap-state.ps1. Needs `az login` and `gh auth login`.
.EXAMPLE
  .\scripts\bootstrap-oidc.ps1 -Repo adibamba/cloudfix-platform -StateAccount stcloudfixtf12345
#>
[CmdletBinding()]
param(
  [Parameter(Mandatory)] [string]$Repo,          # owner/name
  [Parameter(Mandatory)] [string]$StateAccount,  # printed by bootstrap-state.ps1
  [string]$Location = 'eastus',
  [string]$ResourceGroup = 'rg-cloudfix-cicd',
  [string]$IdentityName = 'id-github-cloudfix'
)
$ErrorActionPreference = 'Stop'

# PowerShell does not stop when a native command (az, gh) fails, so check every call.
# Ask az something that may not exist yet. Windows PowerShell 5.1 turns az's stderr into a
# terminating error when ErrorActionPreference is Stop, so relax it just for this call.
function Get-AzOrNull {
  $old = $ErrorActionPreference; $ErrorActionPreference = 'Continue'
  try { $out = & az @args 2>$null } finally { $ErrorActionPreference = $old }
  if ($LASTEXITCODE -ne 0) { return $null }
  return $out
}

function Invoke-Az {
  $out = & az @args
  if ($LASTEXITCODE -ne 0) { throw "az $($args -join ' ') failed (exit $LASTEXITCODE). Read the error above." }
  return $out
}
function Invoke-Gh {
  $out = $input | & gh @args
  if ($LASTEXITCODE -ne 0) { throw "gh $($args -join ' ') failed (exit $LASTEXITCODE). Read the error above." }
  return $out
}

$subId = Invoke-Az account show --query id -o tsv
$tenantId = Invoke-Az account show --query tenantId -o tsv
$scope = "/subscriptions/$subId"

Invoke-Az group create -n $ResourceGroup -l $Location --tags owner=cloudfix purpose=cicd | Out-Null
Invoke-Az identity create -n $IdentityName -g $ResourceGroup --tags owner=cloudfix | Out-Null
$clientId = Invoke-Az identity show -n $IdentityName -g $ResourceGroup --query clientId -o tsv
$principalId = Invoke-Az identity show -n $IdentityName -g $ResourceGroup --query principalId -o tsv

# Which GitHub tokens Azure will accept: one federated credential per "subject".
# Repos created after 15 July 2026 use GitHub's immutable subject format, with the numeric
# owner and repo IDs added: repo:owner@123/repo@456:... It survives renames and stops
# a deleted-and-recreated repo with the same name from inheriting this trust.
$owner, $repoName = $Repo.Split('/')
$ownerId = Invoke-Gh api "repos/$Repo" --jq .owner.id
$repoId  = Invoke-Gh api "repos/$Repo" --jq .id
$prefix  = "repo:$owner@$ownerId/$repoName@$repoId"
$subjects = [ordered]@{
  'gh-main' = "${prefix}:ref:refs/heads/main"
  'gh-pr'   = "${prefix}:pull_request"
  'gh-dev'  = "${prefix}:environment:dev"
  'gh-prod' = "${prefix}:environment:prod"
}
$existing = @{}
(Invoke-Az identity federated-credential list -g $ResourceGroup --identity-name $IdentityName -o json | ConvertFrom-Json) |
  ForEach-Object { $existing[$_.name] = $_.subject }
foreach ($name in $subjects.Keys) {
  $want = $subjects[$name]
  if ($existing.ContainsKey($name) -and $existing[$name] -eq $want) { Write-Host "exists $want"; continue }
  $verb = if ($existing.ContainsKey($name)) { 'update' } else { 'create' }
  Invoke-Az identity federated-credential $verb -g $ResourceGroup --identity-name $IdentityName `
    --name $name --issuer 'https://token.actions.githubusercontent.com' `
    --subject $want --audiences 'api://AzureADTokenExchange' | Out-Null
  Write-Host "trust  $want ($verb)"
}

Write-Host 'Waiting 30 s for the identity to replicate...'
Start-Sleep -Seconds 30

# Least privilege: Contributor cannot write policy or role assignments, so two narrow roles add exactly that.
function Grant-Role([string]$Role, [string]$Scope, [string]$Label) {
  $has = Get-AzOrNull role assignment list --assignee $principalId --scope $Scope --role $Role --query '[0].id' -o tsv
  if ($has) { Write-Host "exists $Role ($Label)"; return }
  Invoke-Az role assignment create --role $Role --assignee-object-id $principalId `
    --assignee-principal-type ServicePrincipal --scope $Scope | Out-Null
  Write-Host "role   $Role ($Label)"
}
foreach ($r in 'Contributor', 'Resource Policy Contributor', 'Role Based Access Control Administrator') {
  Grant-Role $r $scope 'subscription'
}
$saId = Invoke-Az storage account list --query "[?name=='$StateAccount'].id | [0]" -o tsv
if (-not $saId) { throw "State account '$StateAccount' not found. Run bootstrap-state.ps1 first, or check the name." }
Grant-Role 'Storage Blob Data Contributor' $saId 'state account'

# Terraform needs the identity's principal ID (it grants it Key Vault Secrets Officer)
foreach ($envName in 'dev', 'prod') {
  $file = "envs/$envName/terraform.tfvars"
  $text = (Get-Content $file -Raw) -replace 'REPLACE_WITH_PIPELINE_PRINCIPAL_ID', $principalId
  [IO.File]::WriteAllText((Resolve-Path $file), $text, [Text.UTF8Encoding]::new($false))   # no BOM
}

# GitHub side: IDs are variables, not secrets
Invoke-Gh variable set AZURE_CLIENT_ID --repo $Repo --body $clientId
Invoke-Gh variable set AZURE_TENANT_ID --repo $Repo --body $tenantId
Invoke-Gh variable set AZURE_SUBSCRIPTION_ID --repo $Repo --body $subId

# Environments: dev deploys on its own, prod waits for you
$myId = Invoke-Gh api user --jq .id
'{}' | Invoke-Gh api --method PUT "repos/$Repo/environments/dev" --input - | Out-Null
"{`"reviewers`":[{`"type`":`"User`",`"id`":$myId}]}" | Invoke-Gh api --method PUT "repos/$Repo/environments/prod" --input - | Out-Null

Write-Host "`nDone. Identity client ID: $clientId"
Write-Host 'Next: push the repo, then run the whoami workflow from the Actions tab.'

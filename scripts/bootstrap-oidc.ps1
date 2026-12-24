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
  [string]$Location = 'westeurope',
  [string]$ResourceGroup = 'rg-cloudfix-cicd',
  [string]$IdentityName = 'id-github-cloudfix'
)
$ErrorActionPreference = 'Stop'

$subId = az account show --query id -o tsv
$tenantId = az account show --query tenantId -o tsv
$scope = "/subscriptions/$subId"

az group create -n $ResourceGroup -l $Location --tags owner=cloudfix purpose=cicd | Out-Null
az identity create -n $IdentityName -g $ResourceGroup --tags owner=cloudfix | Out-Null
$clientId = az identity show -n $IdentityName -g $ResourceGroup --query clientId -o tsv
$principalId = az identity show -n $IdentityName -g $ResourceGroup --query principalId -o tsv

# Which GitHub tokens Azure will accept: one federated credential per "subject"
$subjects = [ordered]@{
  'gh-main' = "repo:${Repo}:ref:refs/heads/main"
  'gh-pr'   = "repo:${Repo}:pull_request"
  'gh-dev'  = "repo:${Repo}:environment:dev"
  'gh-prod' = "repo:${Repo}:environment:prod"
}
foreach ($name in $subjects.Keys) {
  az identity federated-credential create -g $ResourceGroup --identity-name $IdentityName `
    --name $name --issuer 'https://token.actions.githubusercontent.com' `
    --subject $subjects[$name] --audiences 'api://AzureADTokenExchange' | Out-Null
  Write-Host "trust  $($subjects[$name])"
}

Write-Host 'Waiting 30 s for the identity to replicate...'
Start-Sleep -Seconds 30

# Least privilege: Contributor cannot write policy or role assignments, so two narrow roles add exactly that.
$roles = @('Contributor', 'Resource Policy Contributor', 'Role Based Access Control Administrator')
foreach ($r in $roles) {
  az role assignment create --role $r --assignee-object-id $principalId `
    --assignee-principal-type ServicePrincipal --scope $scope | Out-Null
  Write-Host "role   $r (subscription)"
}
$saId = az storage account list --query "[?name=='$StateAccount'].id | [0]" -o tsv
az role assignment create --role 'Storage Blob Data Contributor' --assignee-object-id $principalId `
  --assignee-principal-type ServicePrincipal --scope $saId | Out-Null
Write-Host 'role   Storage Blob Data Contributor (state account)'

# Terraform needs the identity's principal ID (it grants it Key Vault Secrets Officer)
foreach ($envName in 'dev', 'prod') {
  $file = "envs/$envName/terraform.tfvars"
  (Get-Content $file -Raw) -replace 'REPLACE_WITH_PIPELINE_PRINCIPAL_ID', $principalId | Set-Content $file -Encoding utf8
}

# GitHub side: IDs are variables, not secrets
gh variable set AZURE_CLIENT_ID --repo $Repo --body $clientId
gh variable set AZURE_TENANT_ID --repo $Repo --body $tenantId
gh variable set AZURE_SUBSCRIPTION_ID --repo $Repo --body $subId

# Environments: dev deploys on its own, prod waits for you
$myId = gh api user --jq .id
'{}' | gh api --method PUT "repos/$Repo/environments/dev" --input - | Out-Null
"{`"reviewers`":[{`"type`":`"User`",`"id`":$myId}]}" | gh api --method PUT "repos/$Repo/environments/prod" --input - | Out-Null

Write-Host "`nDone. Identity client ID: $clientId"
Write-Host 'Next: push the repo, then run the whoami workflow from the Actions tab.'

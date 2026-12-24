<#
.SYNOPSIS
  Step 2: creates the Terraform state storage (outside the Terraform it stores) and writes
  its name into envs/dev/backend.tf and envs/prod/backend.tf.
  Run once, from the repo root, after `az login`. Safe to re-run with the same -StorageAccount.
.EXAMPLE
  .\scripts\bootstrap-state.ps1 -Location eastus
  .\scripts\bootstrap-state.ps1 -Location eastus -StorageAccount stcloudfixtf82571   # re-run / repair
#>
[CmdletBinding()]
param(
  [string]$Location = 'eastus',
  [string]$ResourceGroup = 'rg-cloudfix-tfstate',
  [string]$StorageAccount = ('stcloudfixtf' + (Get-Random -Minimum 10000 -Maximum 99999))
)
$ErrorActionPreference = 'Stop'

# PowerShell does not stop when a native command like az fails, so check every call.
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

Write-Host "Subscription: $(Invoke-Az account show --query name -o tsv)"
Write-Host "Storage account: $StorageAccount in $Location"

Invoke-Az group create -n $ResourceGroup -l $Location --tags owner=cloudfix purpose=tfstate | Out-Null

$exists = Get-AzOrNull storage account show -n $StorageAccount -g $ResourceGroup --query name -o tsv
if (-not $exists) {
  Invoke-Az storage account create -n $StorageAccount -g $ResourceGroup -l $Location `
    --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 `
    --allow-blob-public-access false --allow-shared-key-access false `
    --tags owner=cloudfix purpose=tfstate | Out-Null
} else {
  Write-Host 'Storage account already exists, reusing it.'
}

Invoke-Az storage account blob-service-properties update -n $StorageAccount -g $ResourceGroup `
  --enable-versioning true | Out-Null

$saId = Invoke-Az storage account show -n $StorageAccount -g $ResourceGroup --query id -o tsv
$me = Invoke-Az ad signed-in-user show --query id -o tsv
$hasRole = Get-AzOrNull role assignment list --assignee $me --scope $saId --role 'Storage Blob Data Contributor' --query '[0].id' -o tsv
if (-not $hasRole) {
  Invoke-Az role assignment create --role 'Storage Blob Data Contributor' --assignee-object-id $me `
    --assignee-principal-type User --scope $saId | Out-Null
  Write-Host 'Waiting 60 s for the role assignment to take effect...'
  Start-Sleep -Seconds 60
}

$hasContainer = Get-AzOrNull storage container exists -n tfstate --account-name $StorageAccount --auth-mode login --query exists -o tsv
if ($hasContainer -ne 'true') {
  Invoke-Az storage container create -n tfstate --account-name $StorageAccount --auth-mode login | Out-Null
}

foreach ($envName in 'dev', 'prod') {
  $file = "envs/$envName/backend.tf"
  $text = Get-Content $file -Raw
  $text = $text -replace 'storage_account_name = "[^"]*"', "storage_account_name = `"$StorageAccount`""
  [IO.File]::WriteAllText((Resolve-Path $file), $text, [Text.UTF8Encoding]::new($false))   # no BOM
}

Write-Host "`nState storage ready: $StorageAccount"
Write-Host 'Backend files updated. Next: cd envs/dev ; terraform init'
Write-Host "Save for later: STATE_SA=$StorageAccount  STATE_SA_ID=$saId"

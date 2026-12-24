<#
.SYNOPSIS
  Step 2: creates the Terraform state storage (outside the Terraform it stores) and writes
  its name into envs/dev/backend.tf and envs/prod/backend.tf.
  Run once, from the repo root, after `az login`.
.EXAMPLE
  .\scripts\bootstrap-state.ps1 -Location westeurope
#>
[CmdletBinding()]
param(
  [string]$Location = 'westeurope',
  [string]$ResourceGroup = 'rg-cloudfix-tfstate',
  [string]$StorageAccount = ('stcloudfixtf' + (Get-Random -Minimum 10000 -Maximum 99999))
)
$ErrorActionPreference = 'Stop'

Write-Host "Subscription: $(az account show --query name -o tsv)"
az group create -n $ResourceGroup -l $Location --tags owner=cloudfix purpose=tfstate | Out-Null

az storage account create -n $StorageAccount -g $ResourceGroup -l $Location `
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 `
  --allow-blob-public-access false --allow-shared-key-access false `
  --tags owner=cloudfix purpose=tfstate | Out-Null

az storage account blob-service-properties update -n $StorageAccount -g $ResourceGroup `
  --enable-versioning true | Out-Null

$saId = az storage account show -n $StorageAccount -g $ResourceGroup --query id -o tsv
$me = az ad signed-in-user show --query id -o tsv
az role assignment create --role 'Storage Blob Data Contributor' --assignee-object-id $me `
  --assignee-principal-type User --scope $saId | Out-Null

Write-Host 'Waiting 60 s for the role assignment to take effect...'
Start-Sleep -Seconds 60
az storage container create -n tfstate --account-name $StorageAccount --auth-mode login | Out-Null

foreach ($envName in 'dev', 'prod') {
  $file = "envs/$envName/backend.tf"
  (Get-Content $file -Raw) -replace 'REPLACE_WITH_STATE_ACCOUNT', $StorageAccount | Set-Content $file -Encoding utf8
}

Write-Host "`nState storage ready: $StorageAccount"
Write-Host 'Backend files updated. Next: cd envs/dev ; terraform init'
Write-Host "Save for later: STATE_SA=$StorageAccount  STATE_SA_ID=$saId"

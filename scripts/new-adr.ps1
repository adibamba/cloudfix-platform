<#
.SYNOPSIS
  Creates the next numbered decision record from the template.
.EXAMPLE
  .\scripts\new-adr.ps1 -Title "OIDC with a managed identity, not a client secret"
  -> docs/decisions/0001-oidc-with-a-managed-identity-not-a-client-secret.md
#>
param([Parameter(Mandatory)] [string]$Title)
$ErrorActionPreference = 'Stop'

$dir = 'docs/decisions'
$last = Get-ChildItem $dir -Filter '*.md' | Where-Object Name -Match '^\d{4}-' |
  ForEach-Object { [int]$_.Name.Substring(0, 4) } | Sort-Object | Select-Object -Last 1
$num = '{0:D4}' -f ([int]$last + 1)
$slug = ($Title.ToLower() -replace '[^a-z0-9]+', '-').Trim('-')
$path = Join-Path $dir "$num-$slug.md"

(Get-Content "$dir/0000-template.md" -Raw) `
  -replace 'NNNN · Short title stating the decision', "$num · $Title" `
  -replace 'Status: proposed \| accepted \| superseded by NNNN', 'Status: accepted' `
  -replace 'Date: YYYY-MM-DD', "Date: $(Get-Date -Format yyyy-MM-dd)" |
  Set-Content $path -Encoding utf8

Write-Host "Created $path"

<#
.SYNOPSIS
  Creates the CloudFix Platform folder structure and documentation templates in the current folder.
  Use it if you start from an empty repo instead of the starter zip. Safe to run more than once:
  it never overwrites a file that already exists.
.EXAMPLE
  cd C:\Users\<you>\projects\cloudfix-platform
  .\scripts\create-skeleton.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'

$folders = @(
  '.github/workflows', 'docs/decisions', 'docs/screenshots', 'docs/video/raw',
  'scripts', 'envs/dev', 'envs/prod',
  'modules/network', 'modules/keyvault', 'modules/monitoring', 'modules/policy', 'modules/app',
  'app/src', 'app/tests'
)
foreach ($f in $folders) { New-Item -ItemType Directory -Force -Path $f | Out-Null }

function New-FileIfMissing([string]$Path, [string]$Content) {
  if (Test-Path $Path) { Write-Host "skip   $Path (exists)"; return }
  Set-Content -Path $Path -Value $Content -Encoding utf8
  Write-Host "create $Path"
}

New-FileIfMissing 'docs/screenshots/.gitkeep' ''

New-FileIfMissing 'docs/journal.md' @'
# Build journal

One entry per work session, newest at the top.

## YYYY-MM-DD · Step 0: tools and subscription
Did:
Proof:
Learned:
Next:
'@

New-FileIfMissing 'docs/decisions/0000-template.md' @'
# NNNN · Short title stating the decision

Status: proposed | accepted | superseded by NNNN
Date: YYYY-MM-DD

## Context
## Decision
## Rejected options
## Consequences
'@

New-FileIfMissing 'docs/troubleshooting.md' @'
# Troubleshooting log

## Title: what broke
**Step:**
**Symptom:**
**What I checked:**
**Cause:**
**Fix:**
**Prevention:**
**Proof:**
'@

New-FileIfMissing 'README.md' @'
# CloudFix Platform

> One-paragraph summary goes here when the project works (see Step 15).
'@

foreach ($m in 'network', 'keyvault', 'monitoring', 'policy', 'app') {
  foreach ($f in 'main.tf', 'variables.tf', 'outputs.tf') { New-FileIfMissing "modules/$m/$f" '' }
}

Write-Host "`nSkeleton ready. Next: git add . ; git commit -m 'chore: repo and docs skeleton' ; git push"

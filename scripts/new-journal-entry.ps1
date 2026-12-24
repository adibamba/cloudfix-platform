<#
.SYNOPSIS
  Adds a dated entry at the top of docs/journal.md (under the header).
.EXAMPLE
  .\scripts\new-journal-entry.ps1 -Step 2 -Title "remote state"
#>
param(
  [Parameter(Mandatory)] [string]$Step,
  [Parameter(Mandatory)] [string]$Title
)
$ErrorActionPreference = 'Stop'
$path = 'docs/journal.md'
$entry = @"
## $(Get-Date -Format yyyy-MM-dd) · Step ${Step}: $Title
Did:
Proof:
Learned:
Next:

"@
$text = Get-Content $path -Raw
$rx = [regex]::new('(?m)^---\r?\n(\r?\n)?')
if ($rx.IsMatch($text)) { $text = $rx.Replace($text, "---`n`n$entry", 1) } else { $text = $text + "`n" + $entry }
Set-Content $path $text -Encoding utf8 -NoNewline
Write-Host "Added entry for Step $Step to $path"

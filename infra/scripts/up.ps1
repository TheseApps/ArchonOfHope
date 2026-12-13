# Create or reconcile everything. Safe to re-run: Terraform adds what's missing,
# updates what drifted, and leaves what matches alone.
#   .\up.ps1                         # durable tier, then rebuildable tier, then schema
#   .\up.ps1 -SqlLocation westus3    # if a region refuses new SQL servers
#   .\up.ps1 -AutoApprove            # no yes prompts (used by go.ps1)
param([string]$SqlLocation, [switch]$AutoApprove)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$missing = @{ az = "Microsoft.AzureCLI"; terraform = "Hashicorp.Terraform"; sqlcmd = "sqlcmd" }.GetEnumerator() |
  Where-Object { -not (Get-Command $_.Key -ErrorAction SilentlyContinue) }
if ($missing) {
  throw "Missing: $($missing.Key -join ', '). Run: winget install $($missing.Value -join ' ') ; then open a NEW PowerShell window and az login"
}
az account set --subscription f2245188-8947-4af1-893d-f53a30cca284

function Apply([string]$dir, [string[]]$extra) {
  terraform -chdir="$root/$dir" init -upgrade
  if ($LASTEXITCODE -ne 0) { throw "terraform init failed in $dir" }
  if ($AutoApprove) { $extra += "-auto-approve" }
  terraform -chdir="$root/$dir" apply @extra
  if ($LASTEXITCODE -ne 0) { throw "terraform apply failed in $dir" }
}

Write-Host "`n== Durable tier (outputs storage) ==" -ForegroundColor Cyan
Apply "terraform-data" @()

Write-Host "`n== Rebuildable tier (SQL) ==" -ForegroundColor Cyan
$tfArgs = @()
if ($SqlLocation) { $tfArgs += "-var=sql_location=$SqlLocation" }
Apply "terraform" $tfArgs

& "$PSScriptRoot/migrate.ps1"

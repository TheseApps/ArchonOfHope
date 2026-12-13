# Create (or update) everything: Azure resources, then schema.
# .\up.ps1 -SqlLocation westus3   (if a region refuses new SQL servers)
param([string]$SqlLocation)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
$missing = @{ az = "Microsoft.AzureCLI"; terraform = "Hashicorp.Terraform"; sqlcmd = "sqlcmd" }.GetEnumerator() |
  Where-Object { -not (Get-Command $_.Key -ErrorAction SilentlyContinue) }
if ($missing) {
  throw "Missing: $($missing.Key -join ', '). Run: winget install $($missing.Value -join ' ') ; then open a NEW PowerShell window and az login"
}
az account set --subscription f2245188-8947-4af1-893d-f53a30cca284
terraform -chdir="$root/terraform" init -upgrade
$tfArgs = @()
if ($SqlLocation) { $tfArgs += "-var=sql_location=$SqlLocation" }
terraform -chdir="$root/terraform" apply @tfArgs
if ($LASTEXITCODE -ne 0) { throw "terraform apply failed" }
& "$PSScriptRoot/migrate.ps1"

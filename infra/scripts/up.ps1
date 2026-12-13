# Create (or update) everything: Azure resources, then schema.
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
az account set --subscription f2245188-8947-4af1-893d-f53a30cca284
terraform -chdir="$root/terraform" init -upgrade
terraform -chdir="$root/terraform" apply
if ($LASTEXITCODE -ne 0) { throw "terraform apply failed" }
& "$PSScriptRoot/migrate.ps1"

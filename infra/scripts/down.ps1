<#
  .\down.ps1 -DataOnly   # drop all tables via down/ scripts; Azure stays
  .\down.ps1             # destroy the whole resource group (asks to confirm)
#>
param([switch]$DataOnly)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent
if ($DataOnly) { & "$PSScriptRoot/migrate.ps1" -Down -To 0; return }
terraform -chdir="$root/terraform" destroy

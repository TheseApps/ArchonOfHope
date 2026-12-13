<#
  One shot: build everything -> run jobs -> save derived data -> delete everything else.
    .\go.ps1          # full cycle
    .\go.ps1 -Keep    # skip the teardown (to poke around afterwards)
  Teardown only happens after the export succeeds, so outputs are never lost.
#>
param([switch]$Keep)
$ErrorActionPreference = "Stop"
$root = Split-Path $PSScriptRoot -Parent

& "$PSScriptRoot/up.ps1" -AutoApprove

$server = terraform -chdir="$root/terraform" output -raw sql_server_fqdn
$failed = $false
foreach ($job in Get-ChildItem "$root/jobs" -Filter "*.ps1" | Sort-Object Name) {
  Write-Host "`n== Job: $($job.Name) ==" -ForegroundColor Cyan
  try { & $job.FullName -Server $server -Database "archon" }
  catch { Write-Warning "Job $($job.Name) failed: $_"; $failed = $true }
}

Write-Host "`n== Export derived data ==" -ForegroundColor Cyan
& "$PSScriptRoot/export.ps1"   # throws on failure -> no teardown

if ($Keep) { Write-Host "Kept running (-Keep). Tear down later with .\down.ps1"; return }
Write-Host "`n== Teardown (rebuildable tier only) ==" -ForegroundColor Cyan
terraform -chdir="$root/terraform" destroy -auto-approve
if ($failed) { throw "One or more jobs failed; their partial output was still exported." }
Write-Host "`nDone. Only durable storage remains." -ForegroundColor Green

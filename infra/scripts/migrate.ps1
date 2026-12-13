<#
  Applies sql/up/NNNN_*.sql in order, or rolls back with -Down.
  Tracks state in dbo.SchemaVersion. Auth = your `az login` (Entra), no passwords.

  .\migrate.ps1                 # apply all pending
  .\migrate.ps1 -Down -To 0     # roll back everything (tables gone, server stays)
  .\migrate.ps1 -Down -To 3     # roll back to version 3
#>
param(
  [switch]$Down,
  [int]$To = [int]::MaxValue,
  [string]$Database = "archon"
)
$ErrorActionPreference = "Stop"
$root   = Split-Path $PSScriptRoot -Parent
$server = terraform -chdir="$root/terraform" output -raw sql_server_fqdn

function Sql([string]$q, [string]$file) {
  $a = @("-S", $server, "-d", $Database, "--authentication-method", "ActiveDirectoryDefault", "-b", "-h", "-1", "-W")
  if ($file) { $a += @("-i", $file) } else { $a += @("-Q", "SET NOCOUNT ON; $q") }
  $out = & sqlcmd @a
  if ($LASTEXITCODE -ne 0) { throw "sqlcmd failed: $out" }
  $out | ForEach-Object { "$_".Trim() } | Where-Object { $_ }
}

Sql "IF OBJECT_ID('dbo.SchemaVersion') IS NULL CREATE TABLE dbo.SchemaVersion (Version INT PRIMARY KEY, Name NVARCHAR(200) NOT NULL, AppliedUtc DATETIME2(3) NOT NULL DEFAULT SYSUTCDATETIME());" | Out-Null
$current = [int](Sql "SELECT ISNULL(MAX(Version),0) FROM dbo.SchemaVersion;" | Select-Object -Last 1)
Write-Host "Current version: $current"

$files = Get-ChildItem "$root/sql/$(if ($Down) {'down'} else {'up'})" -Filter "*.sql" |
  ForEach-Object { [pscustomobject]@{ V = [int]($_.Name.Split('_')[0]); F = $_ } }

if (-not $Down) {
  foreach ($m in ($files | Where-Object { $_.V -gt $current -and $_.V -le $To } | Sort-Object V)) {
    Write-Host "UP   $($m.F.Name)"
    Sql $null $m.F.FullName | Out-Null
    Sql "INSERT dbo.SchemaVersion (Version, Name) VALUES ($($m.V), N'$($m.F.BaseName)');" | Out-Null
  }
} else {
  if ($To -eq [int]::MaxValue) { throw "Use -To <version> with -Down (0 = everything)." }
  foreach ($m in ($files | Where-Object { $_.V -le $current -and $_.V -gt $To } | Sort-Object V -Descending)) {
    Write-Host "DOWN $($m.F.Name)"
    Sql $null $m.F.FullName | Out-Null
    Sql "DELETE dbo.SchemaVersion WHERE Version = $($m.V);" | Out-Null
  }
}
Write-Host "Now at: $(Sql 'SELECT ISNULL(MAX(Version),0) FROM dbo.SchemaVersion;' | Select-Object -Last 1)"

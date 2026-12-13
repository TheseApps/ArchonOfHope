<#
  Saves derived data (every table in schema dbo, except SchemaVersion) to durable storage.
  Format: one gzipped NDJSON file per table -> outputs/<yyyyMMdd-HHmmss>/<table>.ndjson.gz
  ref.* tables are skipped: they come from the repo and are rebuilt every run.
#>
param([string]$Database = "archon")
$ErrorActionPreference = "Stop"
$root    = Split-Path $PSScriptRoot -Parent
$server  = terraform -chdir="$root/terraform" output -raw sql_server_fqdn
$account = terraform -chdir="$root/terraform-data" output -raw storage_account
$stamp   = Get-Date -Format "yyyyMMdd-HHmmss"
$outDir  = Join-Path $env:TEMP "archon-export-$stamp"
New-Item -ItemType Directory -Path $outDir | Out-Null

$token = az account get-access-token --resource https://database.windows.net/ --query accessToken -o tsv
$cn = New-Object System.Data.SqlClient.SqlConnection("Server=tcp:$server,1433;Database=$Database;Encrypt=True;")
$cn.AccessToken = $token
$cn.Open()
try {
  $cmd = $cn.CreateCommand()
  $cmd.CommandText = "SELECT t.name FROM sys.tables t JOIN sys.schemas s ON s.schema_id = t.schema_id WHERE s.name = 'dbo' AND t.name <> 'SchemaVersion'"
  $tables = @(); $r = $cmd.ExecuteReader(); while ($r.Read()) { $tables += $r.GetString(0) }; $r.Close()

  foreach ($t in $tables) {
    $file = Join-Path $outDir "$t.ndjson.gz"
    $gz = New-Object System.IO.Compression.GZipStream([IO.File]::Create($file), [IO.Compression.CompressionLevel]::Optimal)
    $w  = New-Object System.IO.StreamWriter($gz, [Text.UTF8Encoding]::new($false))
    $cmd.CommandText = "SELECT * FROM dbo.[$t]"
    $r = $cmd.ExecuteReader(); $n = 0
    while ($r.Read()) {
      $row = [ordered]@{}
      for ($i = 0; $i -lt $r.FieldCount; $i++) { if (-not $r.IsDBNull($i)) { $row[$r.GetName($i)] = $r.GetValue($i) } }
      $w.WriteLine(($row | ConvertTo-Json -Compress)); $n++
    }
    $r.Close(); $w.Dispose()
    Write-Host "  $t : $n rows"
  }
} finally { $cn.Close() }

# Upload. Role assignment can take a few minutes to take effect on first run, so retry.
for ($try = 1; $try -le 5; $try++) {
  az storage blob upload-batch --auth-mode login --account-name $account -d "outputs/$stamp" -s $outDir --only-show-errors | Out-Null
  if ($LASTEXITCODE -eq 0) { Write-Host "Exported to $account/outputs/$stamp"; Remove-Item $outDir -Recurse; return }
  Write-Host "Upload not allowed yet, waiting 60s ($try/5)..."; Start-Sleep 60
}
throw "Export upload failed. Local copy kept at $outDir"

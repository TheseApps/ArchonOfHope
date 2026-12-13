# Example job: adds one node. Replace with real work.
# NEWID() is a placeholder until HDI generates the IDs.
param([string]$Server, [string]$Database)
sqlcmd -S $Server -d $Database --authentication-method ActiveDirectoryDefault -b -Q "INSERT dbo.Node (NodeId, DimensionId, Label) VALUES (NEWID(), 1, N'hello from go.ps1');"
if ($LASTEXITCODE -ne 0) { throw "insert failed" }

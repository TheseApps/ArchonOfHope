# jobs

Every `*.ps1` here runs in name order during `scripts/go.ps1`, after the database is built
and before export/teardown. Name them `0010_something.ps1`, `0020_...`.

Each job gets `-Server <fqdn> -Database <name>` and should write its results into `dbo.*` tables.
Anything in `dbo` (except SchemaVersion) is exported; `ref.*` is not.

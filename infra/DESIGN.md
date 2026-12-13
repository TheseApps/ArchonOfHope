# infra design spec

## 1. Two tiers

| | Rebuildable | Durable |
|---|---|---|
| What | Anything defined in code: SQL server, databases, schema | Outputs of our processes |
| Resource group | `rg-archon-<env>` | `rg-archon-data-<env>` |
| Terraform root | `terraform/` | `terraform-data/` (own state) |
| Destroy? | Any time, no worry. Code recreates it. | Never by script. |
| Guards | none | `prevent_destroy` + Azure `CanNotDelete` lock + blob versioning + 14-day soft delete |
| Storage | Azure SQL free offer | Storage account, Standard LRS, Cool tier (cheapest general-purpose) |

Rule: if it can be regenerated from the repo, it is rebuildable. If it can't, it goes in durable.

## 2. Every step is idempotent

`up.ps1` can run any number of times. Terraform compares code to what exists, then:
- **missing** → create
- **matches** → leave alone
- **drifted, updatable** → update in place
- **drifted, not updatable** (e.g. renamed) → destroy and recreate (rebuildable tier only; durable tier refuses)

Something made outside Terraform: bring it in with an `import` block, don't recreate it.

SQL schema follows the same idea: `dbo.SchemaVersion` records what's applied; `migrate.ps1` runs only what's newer. Every `sql/up/NNNN` has a matching `sql/down/NNNN`.

## 3. The one-shot cycle: `go.ps1`

1. **Up**: build durable tier (if missing), then rebuildable tier, then schema. No prompts.
2. **Jobs**: run `jobs/*.ps1` in order. They write results into `dbo.*`.
3. **Export**: every `dbo` table → gzipped NDJSON → `outputs/<timestamp>/` in durable storage.
4. **Teardown**: destroy the rebuildable tier. Only runs if export succeeded.

End state, every time: nothing running, nothing billing, only small cold files left.

## 4. Three kinds of data

| Kind | Where it lives | Example |
|---|---|---|
| Code | Repo | Terraform, SQL, scripts |
| Reference: same answer every time, derived from outside sources | Repo (`ref` schema, seeded by migrations) | City codes, language codes, dimensions |
| Derived: our processes' output | Durable storage, exported each run | Results of jobs |

Rules for derived data: small, minified, normalized; Cool tier or colder.
When a derived answer stops changing, promote it to reference: commit it to the repo and stop exporting it.

## 5. Scripts

| Script | Touches |
|---|---|
| `go.ps1` | everything, then deletes all but durable |
| `up.ps1` | durable (create/reconcile only), then rebuildable, then schema |
| `migrate.ps1` | schema only |
| `down.ps1 -DataOnly` | schema only (drops tables) |
| `export.ps1` | reads `dbo`, writes durable |
| `down.ps1` | rebuildable tier only. Never durable. |

Removing durable storage is a deliberate, manual act: delete the lock in the portal first.

## 6. Naming

`<type>-<project>-[data-]<env>[-<region>]-<6-char hash>` where needed for global uniqueness.
SQL server names include the region, because Azure reserves a name in the region it was first tried.

## 7. Auth

Entra ID (your `az login`) everywhere. No passwords or keys in the repo.

## 8. Open items
- Remote Terraform state (in the durable storage account) once more than one machine runs this.
- Lifecycle rule to move old blobs Cool → Cold/Archive.
- Reload previous derived data on the next run (import from latest export).
- App access: managed identity for the MAUI/back-end apps.

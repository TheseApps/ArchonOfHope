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

## 3. Scripts

| Script | Touches |
|---|---|
| `up.ps1` | durable (create/reconcile only), then rebuildable, then schema |
| `migrate.ps1` | schema only |
| `down.ps1 -DataOnly` | schema only (drops tables) |
| `down.ps1` | rebuildable tier only. Never durable. |

Removing durable storage is a deliberate, manual act: delete the lock in the portal first.

## 4. Naming

`<type>-<project>-[data-]<env>[-<region>]-<6-char hash>` where needed for global uniqueness.
SQL server names include the region, because Azure reserves a name in the region it was first tried.

## 5. Auth

Entra ID (your `az login`) everywhere. No passwords or keys in the repo.

## 6. Open items
- Remote Terraform state (in the durable storage account) once more than one machine runs this.
- Lifecycle rule to move old blobs Cool → Cold/Archive.
- App access: managed identity for the MAUI/back-end apps.

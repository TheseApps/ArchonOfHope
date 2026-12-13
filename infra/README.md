# infra — Azure SQL, as code

Create, use, destroy relational data (with foreign keys) on the **AzSubTheseApps** subscription.

## Needs (once)
`winget install Microsoft.AzureCLI Hashicorp.Terraform sqlcmd` then `az login` as jeff@theseapps.net.

## Use
| Do | Command |
|---|---|
| **One shot: build, run jobs, save outputs, delete the rest** | `.\scripts\go.ps1` |
| Build everything | `.\scripts\up.ps1` |
| Apply new schema files | `.\scripts\migrate.ps1` |
| Roll schema back to N | `.\scripts\migrate.ps1 -Down -To N` |
| Wipe tables, keep Azure | `.\scripts\down.ps1 -DataOnly` |
| Destroy all of it | `.\scripts\down.ps1` |

## Grow it
- New schema: add `sql/up/0002_x.sql` **and** `sql/down/0002_x.sql`.
- More databases: add names to `databases` in `terraform/variables.tf` (free offer: max 10).

See [DESIGN.md](DESIGN.md) for the rules.

## Layout
- `terraform-data/` — durable tier: cheap storage for process outputs, own resource group, delete-locked.
- `terraform/` — rebuildable tier: resource group, SQL server (Entra-only login, no passwords), free-offer DB(s), firewall for this machine.
- `sql/up`, `sql/down` — numbered, paired migrations. State in `dbo.SchemaVersion`.
- `scripts/` — PowerShell wrappers.

## Cost
Free offer: 100k vCore-seconds + 32 GB per DB per month; auto-pauses when used up rather than billing.

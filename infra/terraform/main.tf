terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
    azapi   = { source = "azure/azapi", version = "~> 2.0" }
    http    = { source = "hashicorp/http", version = "~> 3.4" }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

provider "azapi" {}

data "azurerm_client_config" "me" {}

# Your current public IP, so scripts on this machine can reach the database.
data "http" "my_ip" {
  url = "https://api.ipify.org"
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.name}-${var.env}"
  location = var.location
  tags     = local.tags
}

# Entra-only auth: no SQL passwords anywhere. The signed-in user is admin.
resource "azurerm_mssql_server" "sql" {
  name                = "sql-${var.name}-${var.env}-${substr(md5(data.azurerm_client_config.me.subscription_id), 0, 6)}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  version             = "12.0"
  minimum_tls_version = "1.2"

  azuread_administrator {
    login_username              = var.admin_login
    object_id                   = data.azurerm_client_config.me.object_id
    tenant_id                   = data.azurerm_client_config.me.tenant_id
    azuread_authentication_only = true
  }

  tags = local.tags
}

resource "azurerm_mssql_firewall_rule" "me" {
  name             = "this-machine"
  server_id        = azurerm_mssql_server.sql.id
  start_ip_address = chomp(data.http.my_ip.response_body)
  end_ip_address   = chomp(data.http.my_ip.response_body)
}

resource "azurerm_mssql_firewall_rule" "azure" {
  name             = "azure-services"
  server_id        = azurerm_mssql_server.sql.id
  start_ip_address = "0.0.0.0"
  end_ip_address   = "0.0.0.0"
}

# Free-offer database (100k vCore-sec + 32 GB per month, pauses when used up).
# azapi, because the free-offer flags are ARM properties azurerm doesn't expose.
resource "azapi_resource" "db" {
  for_each  = toset(var.databases)
  type      = "Microsoft.Sql/servers/databases@2023-08-01-preview"
  name      = each.value
  parent_id = azurerm_mssql_server.sql.id
  location  = azurerm_resource_group.rg.location

  body = {
    sku = { name = "GP_S_Gen5_2", tier = "GeneralPurpose" }
    properties = {
      useFreeLimit                = true
      freeLimitExhaustionBehavior = "AutoPause"
      autoPauseDelay              = 60
      minCapacity                 = 0.5
      maxSizeBytes                = 34359738368
    }
  }

  tags = local.tags
}

locals {
  tags = { project = var.name, env = var.env, managed_by = "terraform" }
}

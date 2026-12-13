# DURABLE tier: outputs of our processes. Never destroyed by scripts.
# Separate root module + separate state + delete lock.
terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = { source = "hashicorp/azurerm", version = "~> 4.0" }
  }
}

provider "azurerm" {
  features {}
  subscription_id = var.subscription_id
}

variable "subscription_id" {
  type    = string
  default = "f2245188-8947-4af1-893d-f53a30cca284" # AzSubTheseApps
}
variable "name" {
  type    = string
  default = "archon"
}
variable "env" {
  type    = string
  default = "dev"
}
variable "location" {
  type    = string
  default = "westus2"
}
# Blob containers for process output. Add names; never remove one holding data.
variable "containers" {
  type    = list(string)
  default = ["outputs"]
}

locals {
  tags = { project = var.name, env = var.env, tier = "durable", managed_by = "terraform" }
}

resource "azurerm_resource_group" "data" {
  name     = "rg-${var.name}-data-${var.env}"
  location = var.location
  tags     = local.tags
  lifecycle { prevent_destroy = true }
}

# Cheapest general storage: Standard, locally redundant, Cool by default.
resource "azurerm_storage_account" "data" {
  name                            = "st${var.name}${var.env}${substr(md5(azurerm_resource_group.data.id), 0, 6)}"
  resource_group_name             = azurerm_resource_group.data.name
  location                        = azurerm_resource_group.data.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  access_tier                     = "Cool"
  min_tls_version                 = "TLS1_2"
  allow_nested_items_to_be_public = false

  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 14 }
    container_delete_retention_policy { days = 14 }
  }

  tags = local.tags
  lifecycle { prevent_destroy = true }
}

resource "azurerm_storage_container" "c" {
  for_each              = toset(var.containers)
  name                  = each.value
  storage_account_id    = azurerm_storage_account.data.id
  container_access_type = "private"
}

data "azurerm_client_config" "me" {}

# Lets your az login upload/download outputs (no storage keys).
resource "azurerm_role_assignment" "me_blob" {
  scope                = azurerm_storage_account.data.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.me.object_id
}

# Azure-side guard: nothing in this group can be deleted until the lock is removed.
resource "azurerm_management_lock" "keep" {
  name       = "do-not-delete"
  scope      = azurerm_resource_group.data.id
  lock_level = "CanNotDelete"
  notes      = "Durable outputs. Remove deliberately, by hand."
}

output "storage_account" {
  value = azurerm_storage_account.data.name
}
output "resource_group" {
  value = azurerm_resource_group.data.name
}

output "sql_server_fqdn" {
  value = azurerm_mssql_server.sql.fully_qualified_domain_name
}

output "databases" {
  value = var.databases
}

output "resource_group" {
  value = azurerm_resource_group.rg.name
}

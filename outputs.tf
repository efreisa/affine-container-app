output "resource_group_name" {
  description = "Resource group name"
  value       = azurerm_resource_group.this.name
}

output "container_app_name" {
  description = "Name of the AFFiNE Azure Container App"
  value       = azurerm_container_app.affine.name
}

output "container_app_url" {
  description = "Default URL of the AFFiNE Azure Container App"
  value       = "https://${azurerm_container_app.affine.latest_revision_fqdn}"
}

output "container_app_fqdn" {
  description = "FQDN of the AFFiNE Azure Container App"
  value       = azurerm_container_app.affine.latest_revision_fqdn
}

output "postgres_fqdn" {
  description = "PostgreSQL Flexible Server FQDN"
  value       = azurerm_postgresql_flexible_server.this.fqdn
}

output "postgresql_server_name" {
  description = "Name of the PostgreSQL Flexible Server"
  value       = azurerm_postgresql_flexible_server.this.name
}

output "postgres_database_name" {
  description = "PostgreSQL database name"
  value       = azurerm_postgresql_flexible_server_database.affine.name
}

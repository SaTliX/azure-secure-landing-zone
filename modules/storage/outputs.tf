output "id" {
  description = "Storage account ID."
  value       = azurerm_storage_account.this.id
}

output "container_ids" {
  description = "Container resource IDs by name, used as role assignment scopes."
  value       = { for k, c in azurerm_storage_container.this : k => c.id }
}

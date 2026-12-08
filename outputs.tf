output "resource_group_names" {
  description = "Resource groups by concern."
  value       = { for k, rg in azurerm_resource_group.this : k => rg.name }
}

output "key_vault_uri" {
  description = "Key Vault URI, reachable only from the VNets."
  value       = module.key_vault.uri
}

output "workload_identity_client_id" {
  description = "Client ID the application uses to authenticate as the workload identity."
  value       = azurerm_user_assigned_identity.workload.client_id
}

output "log_analytics_workspace_id" {
  description = "Central workspace for logs and traffic analytics."
  value       = module.monitoring.workspace_id
}

output "workspace_id" {
  description = "Resource ID of the Log Analytics workspace."
  value       = azurerm_log_analytics_workspace.this.id
}

output "workspace_guid" {
  description = "Workspace (customer) ID, used by traffic analytics."
  value       = azurerm_log_analytics_workspace.this.workspace_id
}

output "flow_logs_storage_account_id" {
  description = "Storage account receiving VNet flow logs."
  value       = azurerm_storage_account.flow_logs.id
}

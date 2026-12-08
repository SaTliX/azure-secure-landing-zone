output "assignment_ids" {
  description = "Policy assignment IDs by resource group and policy."
  value       = { for k, a in azurerm_resource_group_policy_assignment.this : k => a.id }
}

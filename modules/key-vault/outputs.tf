output "id" {
  description = "Key Vault ID."
  value       = azurerm_key_vault.this.id
}

output "uri" {
  description = "Vault URI (resolves to the private endpoint inside the VNets)."
  value       = azurerm_key_vault.this.vault_uri
}

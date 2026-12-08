mock_provider "azurerm" {}

variables {
  name                       = "kv-slz-dev-ab123"
  location                   = "switzerlandnorth"
  resource_group_name        = "rg-security-slz-dev-chn"
  tenant_id                  = "11111111-1111-1111-1111-111111111111"
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-slz-dev-chn/providers/Microsoft.Network/virtualNetworks/vnet-hub-slz-dev-chn/subnets/snet-private-endpoints"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-slz-dev-chn/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-monitoring-slz-dev-chn/providers/Microsoft.OperationalInsights/workspaces/log-slz-dev-chn"
  tags                       = { owner = "secops" }
}

run "private_rbac_vault" {
  command = plan

  module {
    source = "./modules/key-vault"
  }

  assert {
    condition     = azurerm_key_vault.this.rbac_authorization_enabled
    error_message = "Access must be granted with Azure RBAC, not vault access policies."
  }

  assert {
    condition     = azurerm_key_vault.this.public_network_access_enabled == false
    error_message = "The vault must not be reachable from the Internet."
  }

  assert {
    condition     = azurerm_key_vault.this.network_acls[0].default_action == "Deny" && azurerm_key_vault.this.network_acls[0].bypass == "None"
    error_message = "The vault firewall must deny everything, trusted services included."
  }

  assert {
    condition     = azurerm_private_endpoint.this.private_service_connection[0].subresource_names == tolist(["vault"])
    error_message = "The vault must be exposed through its private endpoint."
  }
}

run "secrets_cannot_be_destroyed" {
  command = plan

  module {
    source = "./modules/key-vault"
  }

  assert {
    condition     = azurerm_key_vault.this.purge_protection_enabled
    error_message = "Purge protection must be on: a compromised admin cannot erase secrets for good."
  }

  assert {
    condition     = azurerm_key_vault.this.soft_delete_retention_days == 90
    error_message = "Deleted secrets must stay recoverable for 90 days."
  }
}

run "audit_logs" {
  command = plan

  module {
    source = "./modules/key-vault"
  }

  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.this.enabled_log : l.category_group], "audit")
    error_message = "Every vault operation must be audited."
  }
}

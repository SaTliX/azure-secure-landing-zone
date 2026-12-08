# Unit tests of the workload storage module, planned against a mocked azurerm
# provider: no Azure account or credentials needed.

mock_provider "azurerm" {}

variables {
  name                       = "stslzdevab123"
  location                   = "switzerlandnorth"
  resource_group_name        = "rg-workload-slz-dev-chn"
  containers                 = ["app-data"]
  soft_delete_days           = 14
  private_endpoint_subnet_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-slz-dev-chn/providers/Microsoft.Network/virtualNetworks/vnet-hub-slz-dev-chn/subnets/snet-private-endpoints"
  private_dns_zone_id        = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-network-slz-dev-chn/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-monitoring-slz-dev-chn/providers/Microsoft.OperationalInsights/workspaces/log-slz-dev-chn"
  tags                       = { owner = "secops" }
}

run "no_keys_no_public_access" {
  command = plan

  module {
    source = "./modules/storage"
  }

  assert {
    condition     = azurerm_storage_account.this.shared_access_key_enabled == false
    error_message = "Account keys and SAS must be disabled: Entra ID only."
  }

  assert {
    condition     = azurerm_storage_account.this.public_network_access == "Disabled"
    error_message = "The account must not be reachable from the Internet."
  }

  assert {
    condition     = azurerm_storage_account.this.network_rules[0].default_action == "Deny"
    error_message = "The storage firewall must deny by default."
  }

  assert {
    condition     = azurerm_storage_account.this.allow_nested_items_to_be_public == false
    error_message = "Anonymous blob access must be impossible."
  }

  assert {
    condition     = azurerm_storage_account.this.min_tls_version == "TLS1_2" && azurerm_storage_account.this.https_traffic_only_enabled
    error_message = "HTTPS with TLS 1.2 or later only."
  }

  assert {
    condition     = azurerm_storage_account.this.allowed_copy_scope == "PrivateLink"
    error_message = "Copies to accounts outside the private network must be refused (exfiltration)."
  }
}

run "recoverable_after_deletion" {
  command = plan

  module {
    source = "./modules/storage"
  }

  assert {
    condition     = azurerm_storage_account.this.blob_properties[0].versioning_enabled
    error_message = "Blob versioning must be on, so overwritten data can be recovered."
  }

  assert {
    condition     = azurerm_storage_account.this.blob_properties[0].delete_retention_policy[0].days >= 7
    error_message = "Deleted blobs must stay recoverable for at least 7 days."
  }

  assert {
    condition     = azurerm_storage_account.this.blob_properties[0].container_delete_retention_policy[0].days >= 7
    error_message = "Deleted containers must stay recoverable for at least 7 days."
  }
}

run "private_endpoint_and_logs" {
  command = plan

  module {
    source = "./modules/storage"
  }

  assert {
    condition     = azurerm_private_endpoint.blob.private_service_connection[0].subresource_names == tolist(["blob"])
    error_message = "The blob service must be exposed through the private endpoint."
  }

  assert {
    condition     = alltrue([for c in azurerm_storage_container.this : c.container_access_type == "private"])
    error_message = "Every container must be private."
  }

  assert {
    condition     = contains([for l in azurerm_monitor_diagnostic_setting.blob.enabled_log : l.category_group], "allLogs")
    error_message = "Blob read, write and delete logs must be collected."
  }
}

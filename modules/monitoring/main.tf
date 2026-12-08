# Central logging: one Log Analytics workspace for every diagnostic setting,
# the subscription Activity Log, and a storage account for VNet flow logs.

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  sku                 = "PerGB2018"
  retention_in_days   = var.retention_days
  daily_quota_gb      = var.daily_quota_gb

  # Agents and users authenticate with Entra ID, not with the workspace key.
  local_authentication_enabled = false

  tags = var.tags
}

# Who changed what in the subscription (role assignments, policy, deletions).
resource "azurerm_monitor_diagnostic_setting" "activity_log" {
  name                       = "activity-to-log-analytics"
  target_resource_id         = "/subscriptions/${var.subscription_id}"
  log_analytics_workspace_id = azurerm_log_analytics_workspace.this.id

  dynamic "enabled_log" {
    for_each = ["Administrative", "Security", "Policy", "Alert", "ServiceHealth", "Recommendation"]
    content {
      category = enabled_log.value
    }
  }
}

# VNet flow logs must land in a storage account. Only trusted Azure services
# (Network Watcher) can reach it; nobody needs it from the Internet.
resource "azurerm_storage_account" "flow_logs" {
  #checkov:skip=CKV_AZURE_59:Network Watcher writes through the trusted-services bypass, which needs "selected networks" rather than Disabled; default_action is Deny.
  #checkov:skip=CKV2_AZURE_33:No private endpoint: only Network Watcher writes here, through the trusted-services bypass.
  #checkov:skip=CKV2_AZURE_40:Account keys stay enabled until flow logs to a keyless account are verified on a real deployment (Z-7 in docs/design-review.md).
  #checkov:skip=CKV_AZURE_33:The queue service is not used by this account.
  #checkov:skip=CKV_AZURE_206:ZRS keeps three copies in the region; GRS would double the cost of network telemetry (Z-8).
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys plus infrastructure encryption; customer-managed keys are a follow-up (Z-9).
  name                     = "stfl${var.storage_suffix}"
  location                 = var.location
  resource_group_name      = var.resource_group_name
  account_tier             = "Standard"
  account_replication_type = "ZRS"
  account_kind             = "StorageV2"

  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  allow_nested_items_to_be_public   = false
  cross_tenant_replication_enabled  = false
  infrastructure_encryption_enabled = true
  default_to_oauth_authentication   = true
  # Kept on until Network Watcher is verified with a keyless account (Z-7);
  # written explicitly so the exception is visible in review.
  shared_access_key_enabled = true

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices", "Logging", "Metrics"]
  }

  blob_properties {
    delete_retention_policy {
      days = 7
    }
  }

  # Any SAS issued by mistake expires within the hour.
  sas_policy {
    expiration_period = "00.01:00:00"
    expiration_action = "Block"
  }

  tags = var.tags
}

# Keep flow logs for the retention period, then delete them.
resource "azurerm_storage_management_policy" "flow_logs" {
  storage_account_id = azurerm_storage_account.flow_logs.id

  rule {
    name    = "expire-flow-logs"
    enabled = true
    filters {
      blob_types = ["blockBlob"]
    }
    actions {
      base_blob {
        delete_after_days_since_modification_greater_than = var.retention_days
      }
    }
  }
}

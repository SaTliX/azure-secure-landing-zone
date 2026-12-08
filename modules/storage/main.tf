# Workload storage: Entra ID authentication only (no account keys, no SAS),
# private endpoint only, versioning and soft delete against ransomware-style
# deletion, and blob access logs in the workspace.

resource "azurerm_storage_account" "this" {
  #checkov:skip=CKV_AZURE_59:False positive: Checkov reads the azurerm 4 attribute public_network_access_enabled; azurerm 5 uses public_network_access = "Disabled", set below and asserted in tests/storage.tftest.hcl (Z-5).
  #checkov:skip=CKV_AZURE_36:Deliberate: with public access disabled there is no firewall path to open, not even for trusted services.
  #checkov:skip=CKV_AZURE_33:The queue service is not used by this account.
  #checkov:skip=CKV_AZURE_206:ZRS keeps three copies in the region; geo-replication is a business continuity decision left to the workload (Z-8).
  #checkov:skip=CKV2_AZURE_1:Microsoft-managed keys plus infrastructure encryption; customer-managed keys are a follow-up (Z-9).
  name                     = var.name
  location                 = var.location
  resource_group_name      = var.resource_group_name
  account_tier             = "Standard"
  account_replication_type = "ZRS"
  account_kind             = "StorageV2"

  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  public_network_access             = "Disabled"
  allow_nested_items_to_be_public   = false
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  cross_tenant_replication_enabled  = false
  infrastructure_encryption_enabled = true
  local_user_enabled                = false
  sftp_enabled                      = false
  allowed_copy_scope                = "PrivateLink"

  blob_properties {
    versioning_enabled = true

    delete_retention_policy {
      days = var.soft_delete_days
    }

    container_delete_retention_policy {
      days = var.soft_delete_days
    }
  }

  network_rules {
    default_action = "Deny"
    bypass         = ["None"]
  }

  tags = var.tags
}

resource "azurerm_storage_container" "this" {
  #checkov:skip=CKV2_AZURE_21:Blob read/write/delete logs are collected by the blob-to-log-analytics diagnostic setting below.
  for_each = toset(var.containers)

  name                  = each.value
  storage_account_id    = azurerm_storage_account.this.id
  container_access_type = "private"
}

resource "azurerm_private_endpoint" "blob" {
  name                = "pe-${var.name}-blob"
  location            = var.location
  resource_group_name = var.resource_group_name
  subnet_id           = var.private_endpoint_subnet_id

  private_service_connection {
    name                           = "psc-${var.name}-blob"
    private_connection_resource_id = azurerm_storage_account.this.id
    subresource_names              = ["blob"]
    is_manual_connection           = false
  }

  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [var.private_dns_zone_id]
  }

  tags = var.tags
}

# Read, write and delete operations on blobs.
resource "azurerm_monitor_diagnostic_setting" "blob" {
  name                       = "blob-to-log-analytics"
  target_resource_id         = "${azurerm_storage_account.this.id}/blobServices/default"
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}

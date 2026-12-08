data "azurerm_client_config" "current" {}

locals {
  region_short = { switzerlandnorth = "chn", switzerlandwest = "chw" }[var.location]
  name_suffix  = "${var.project}-${var.environment}-${local.region_short}"

  tags = {
    project     = var.project
    environment = var.environment
    owner       = var.owner
    managed_by  = "terraform"
  }

  # One resource group per concern, so that access can be granted per concern.
  resource_groups = ["network", "security", "monitoring", "workload"]

  private_dns_zones = {
    key_vault = "privatelink.vaultcore.azure.net"
    blob      = "privatelink.blob.core.windows.net"
  }
}

# Storage account and Key Vault names are global: add a random suffix.
resource "random_string" "suffix" {
  length  = 5
  lower   = true
  upper   = false
  numeric = true
  special = false
}

resource "azurerm_resource_group" "this" {
  for_each = toset(local.resource_groups)

  name     = "rg-${each.key}-${local.name_suffix}"
  location = var.location
  tags     = local.tags
}

module "monitoring" {
  source = "./modules/monitoring"

  name_suffix         = local.name_suffix
  storage_suffix      = "${var.project}${var.environment}${random_string.suffix.result}"
  location            = var.location
  resource_group_name = azurerm_resource_group.this["monitoring"].name
  subscription_id     = var.subscription_id
  retention_days      = var.log_retention_days
  daily_quota_gb      = var.log_daily_quota_gb
  tags                = local.tags
}

module "network" {
  source = "./modules/network"

  name_suffix         = local.name_suffix
  location            = var.location
  resource_group_name = azurerm_resource_group.this["network"].name

  hub_address_space   = var.hub_address_space
  spoke_address_space = var.spoke_address_space
  hub_subnets = {
    management        = cidrsubnet(var.hub_address_space, 8, 1)
    private_endpoints = cidrsubnet(var.hub_address_space, 8, 2)
  }
  spoke_subnets = {
    app = cidrsubnet(var.spoke_address_space, 8, 1)
  }

  admin_source_cidrs = var.admin_source_cidrs
  private_dns_zones  = values(local.private_dns_zones)

  log_analytics_workspace_id     = module.monitoring.workspace_id
  log_analytics_workspace_guid   = module.monitoring.workspace_guid
  flow_logs_storage_account_id   = module.monitoring.flow_logs_storage_account_id
  flow_log_retention_days        = var.log_retention_days
  network_watcher_name           = coalesce(var.network_watcher_name, "NetworkWatcher_${var.location}")
  network_watcher_resource_group = var.network_watcher_resource_group

  tags = local.tags
}

module "key_vault" {
  source = "./modules/key-vault"

  name                       = "kv-${var.project}-${var.environment}-${random_string.suffix.result}"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this["security"].name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  private_endpoint_subnet_id = module.network.subnet_ids["private_endpoints"]
  private_dns_zone_id        = module.network.private_dns_zone_ids[local.private_dns_zones.key_vault]
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

module "storage" {
  source = "./modules/storage"

  name                       = "st${var.project}${var.environment}${random_string.suffix.result}"
  location                   = var.location
  resource_group_name        = azurerm_resource_group.this["workload"].name
  containers                 = ["app-data"]
  soft_delete_days           = 14
  private_endpoint_subnet_id = module.network.subnet_ids["private_endpoints"]
  private_dns_zone_id        = module.network.private_dns_zone_ids[local.private_dns_zones.blob]
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

# The workload's identity: no password or key to store anywhere.
resource "azurerm_user_assigned_identity" "workload" {
  name                = "id-app-${local.name_suffix}"
  location            = var.location
  resource_group_name = azurerm_resource_group.this["workload"].name
  tags                = local.tags
}

# Least privilege: read secrets from this vault, read blobs from this one
# container. No Contributor, no Owner, no subscription-wide scope.
locals {
  workload_roles = {
    kv-secrets = {
      role  = "Key Vault Secrets User"
      scope = module.key_vault.id
    }
    blob-read = {
      role  = "Storage Blob Data Reader"
      scope = module.storage.container_ids["app-data"]
    }
  }
}

resource "azurerm_role_assignment" "workload" {
  for_each = local.workload_roles

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = azurerm_user_assigned_identity.workload.principal_id
  principal_type       = "ServicePrincipal"
}

module "governance" {
  source = "./modules/governance"

  resource_group_ids = { for k, rg in azurerm_resource_group.this : k => rg.id }
  allowed_locations  = ["switzerlandnorth", "switzerlandwest"]
  enforcement_effect = var.policy_effect
}

# DELIBERATELY INSECURE - never deploy.
#
# CI runs Checkov on this folder and expects it to FAIL. It proves that the
# security gate on the real code is not passing because it checks nothing.
# Each resource carries one classic mistake.

terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
  }
}

provider "azurerm" {
  features {}
}

resource "azurerm_resource_group" "demo" {
  name     = "rg-insecure-demo"
  location = "switzerlandnorth"
}

# Storage open to the Internet, account keys enabled, anonymous blobs allowed.
resource "azurerm_storage_account" "open" {
  name                            = "stinsecuredemo001"
  resource_group_name             = azurerm_resource_group.demo.name
  location                        = azurerm_resource_group.demo.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_0"
  allow_nested_items_to_be_public = true
  public_network_access           = "Enabled"
}

# SSH from anywhere.
resource "azurerm_network_security_group" "open" {
  name                = "nsg-insecure-demo"
  location            = azurerm_resource_group.demo.location
  resource_group_name = azurerm_resource_group.demo.name

  security_rule {
    name                       = "ssh-from-anywhere"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

data "azurerm_client_config" "current" {}

# Public vault, no purge protection.
resource "azurerm_key_vault" "open" {
  name                          = "kv-insecure-demo-001"
  location                      = azurerm_resource_group.demo.location
  resource_group_name           = azurerm_resource_group.demo.name
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = false
  public_network_access_enabled = true
  purge_protection_enabled      = false
}

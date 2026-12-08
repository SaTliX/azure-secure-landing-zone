terraform {
  required_version = ">= 1.9.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 5.16"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.7"
    }
  }

  # Remote state in an Azure storage account, with Entra ID auth (no access
  # key). Settings come from backend.hcl: see backend.hcl.example.
  backend "azurerm" {}
}

provider "azurerm" {
  subscription_id = var.subscription_id

  # Data-plane calls use Entra ID, since storage account keys are disabled.
  storage_use_azuread = true

  features {
    key_vault {
      # Purge protection is on: never try to purge on destroy.
      purge_soft_delete_on_destroy = false
    }
    resource_group {
      prevent_deletion_if_contains_resources = true
    }
  }
}

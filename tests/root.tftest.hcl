# Whole landing zone: input guardrails and least-privilege access.

mock_provider "azurerm" {
  mock_data "azurerm_client_config" {
    defaults = {
      tenant_id       = "11111111-1111-1111-1111-111111111111"
      subscription_id = "00000000-0000-0000-0000-000000000000"
      object_id       = "33333333-3333-3333-3333-333333333333"
      client_id       = "44444444-4444-4444-4444-444444444444"
    }
  }

  mock_data "azurerm_policy_definition_built_in" {
    defaults = {
      id = "/providers/Microsoft.Authorization/policyDefinitions/00000000-0000-0000-0000-000000000001"
    }
  }

  mock_data "azurerm_network_watcher" {
    defaults = {
      id                  = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/NetworkWatcherRG/providers/Microsoft.Network/networkWatchers/NetworkWatcher_switzerlandnorth"
      name                = "NetworkWatcher_switzerlandnorth"
      resource_group_name = "NetworkWatcherRG"
      location            = "switzerlandnorth"
    }
  }
}

variables {
  subscription_id = "00000000-0000-0000-0000-000000000000"
  owner           = "secops"
}

run "plan_with_defaults" {
  command = plan

  assert {
    condition     = length(azurerm_resource_group.this) == 4
    error_message = "One resource group per concern: network, security, monitoring, workload."
  }

  assert {
    condition     = alltrue([for rg in azurerm_resource_group.this : rg.tags["owner"] == "secops"])
    error_message = "Every resource group carries the owner tag."
  }

  assert {
    condition     = length(module.governance.assignment_ids) == 24
    error_message = "Six baseline policies on each of the four resource groups."
  }
}

run "workload_identity_is_least_privilege" {
  command = plan

  assert {
    condition = alltrue([
      for a in azurerm_role_assignment.workload :
      !contains(["Owner", "Contributor", "User Access Administrator", "Key Vault Administrator", "Storage Blob Data Owner"], a.role_definition_name)
    ])
    error_message = "The workload identity must not get an administrative role."
  }

  assert {
    condition     = toset([for a in azurerm_role_assignment.workload : a.role_definition_name]) == toset(["Key Vault Secrets User", "Storage Blob Data Reader"])
    error_message = "The workload identity reads secrets and blobs, nothing else."
  }
}

# Input guardrails: each of these plans must be refused.

run "rejects_admin_access_from_anywhere" {
  command = plan
  variables {
    admin_source_cidrs = ["0.0.0.0/0"]
  }
  expect_failures = [var.admin_source_cidrs]
}

run "rejects_wide_admin_range" {
  command = plan
  variables {
    admin_source_cidrs = ["198.51.100.0/28", "203.0.113.0/16"]
  }
  expect_failures = [var.admin_source_cidrs]
}

run "rejects_region_outside_switzerland" {
  command = plan
  variables {
    location = "westeurope"
  }
  expect_failures = [var.location]
}

run "rejects_spoke_inside_hub" {
  command = plan
  variables {
    spoke_address_space = "10.10.128.0/17"
  }
  expect_failures = [var.spoke_address_space]
}

run "rejects_hub_inside_spoke" {
  command = plan
  variables {
    spoke_address_space = "10.0.0.0/8"
  }
  expect_failures = [var.spoke_address_space]
}

run "rejects_short_log_retention" {
  command = plan
  variables {
    log_retention_days = 30
  }
  expect_failures = [var.log_retention_days]
}

run "rejects_disabled_policies" {
  command = plan
  variables {
    policy_effect = "Disabled"
  }
  expect_failures = [var.policy_effect]
}

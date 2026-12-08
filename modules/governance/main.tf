# Azure Policy guardrails on the landing zone resource groups. The Terraform
# code already sets these properties; the policies stop someone from undoing
# them later in the portal or with another tool.

locals {
  policies = {
    allowed-locations = {
      display_name = "Allowed locations"
      parameters   = { listOfAllowedLocations = { value = var.allowed_locations } }
    }
    require-owner-tag = {
      display_name = "Require a tag on resources"
      parameters   = { tagName = { value = "owner" } }
    }
    kv-purge-protection = {
      display_name = "Key vaults should have deletion protection enabled"
      parameters   = { effect = { value = var.enforcement_effect } }
    }
    kv-no-public-access = {
      display_name = "Azure Key Vault should disable public network access"
      parameters   = { effect = { value = var.enforcement_effect } }
    }
    st-no-shared-key = {
      display_name = "Storage accounts should prevent shared key access"
      parameters   = { effect = { value = var.enforcement_effect } }
    }
    st-no-public-access = {
      display_name = "Storage accounts should disable public network access"
      parameters   = { effect = { value = var.enforcement_effect } }
    }
  }

  assignments = {
    for pair in setproduct(keys(local.policies), keys(var.resource_group_ids)) :
    "${pair[1]}/${pair[0]}" => { policy = pair[0], resource_group = pair[1] }
  }
}

# Built-in definitions are looked up by display name, so no GUID is hard-coded.
data "azurerm_policy_definition_built_in" "this" {
  for_each     = local.policies
  display_name = each.value.display_name
}

resource "azurerm_resource_group_policy_assignment" "this" {
  for_each = local.assignments

  name                 = each.value.policy
  resource_group_id    = var.resource_group_ids[each.value.resource_group]
  policy_definition_id = data.azurerm_policy_definition_built_in.this[each.value.policy].id
  display_name         = "${local.policies[each.value.policy].display_name} (${each.value.resource_group})"
  parameters           = jsonencode(local.policies[each.value.policy].parameters)

  non_compliance_message {
    content = "Blocked by the landing zone baseline: ${local.policies[each.value.policy].display_name}."
  }
}

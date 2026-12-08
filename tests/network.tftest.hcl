mock_provider "azurerm" {}

variables {
  name_suffix         = "slz-dev-chn"
  location            = "switzerlandnorth"
  resource_group_name = "rg-network-slz-dev-chn"
  hub_address_space   = "10.10.0.0/16"
  spoke_address_space = "10.20.0.0/16"
  hub_subnets = {
    management        = "10.10.1.0/24"
    private_endpoints = "10.10.2.0/24"
  }
  spoke_subnets = {
    app = "10.20.1.0/24"
  }
  admin_source_cidrs             = []
  private_dns_zones              = ["privatelink.vaultcore.azure.net", "privatelink.blob.core.windows.net"]
  log_analytics_workspace_id     = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-monitoring-slz-dev-chn/providers/Microsoft.OperationalInsights/workspaces/log-slz-dev-chn"
  log_analytics_workspace_guid   = "22222222-2222-2222-2222-222222222222"
  flow_logs_storage_account_id   = "/subscriptions/00000000-0000-0000-0000-000000000000/resourceGroups/rg-monitoring-slz-dev-chn/providers/Microsoft.Storage/storageAccounts/stflslzdevab123"
  flow_log_retention_days        = 90
  network_watcher_name           = "NetworkWatcher_switzerlandnorth"
  network_watcher_resource_group = "NetworkWatcherRG"
  tags                           = { owner = "secops" }
}

run "deny_by_default" {
  command = plan

  module {
    source = "./modules/network"
  }

  assert {
    condition = alltrue([
      for nsg in azurerm_network_security_group.this : length([
        for r in nsg.security_rule : r
        if r.access == "Deny" && r.priority == 4096 && r.source_address_prefix == "*" && r.destination_address_prefix == "*"
      ]) == 2
    ])
    error_message = "Every NSG must end with an explicit deny-all, inbound and outbound."
  }

  assert {
    condition     = alltrue([for s in azurerm_subnet.this : s.default_outbound_access_enabled == false])
    error_message = "No subnet may reach the Internet through Azure's implicit outbound access."
  }

  assert {
    condition = alltrue(flatten([
      for nsg in azurerm_network_security_group.this : [
        for r in nsg.security_rule :
        !contains(concat([r.source_address_prefix], r.source_address_prefixes == null ? [] : tolist(r.source_address_prefixes)), "Internet") &&
        !(r.access == "Allow" && r.source_address_prefix == "*")
      ]
    ]))
    error_message = "No allow rule may take Internet or any source."
  }
}

run "management_closed_by_default" {
  command = plan

  module {
    source = "./modules/network"
  }

  assert {
    condition     = length([for r in azurerm_network_security_group.this["management"].security_rule : r if r.access == "Allow"]) == 0
    error_message = "Without admin_source_cidrs, the management subnet accepts nothing."
  }
}

run "management_opened_to_one_range" {
  command = plan

  variables {
    admin_source_cidrs = ["198.51.100.0/28"]
  }

  module {
    source = "./modules/network"
  }

  assert {
    condition = anytrue([
      for r in azurerm_network_security_group.this["management"].security_rule :
      r.access == "Allow" && tolist(r.source_address_prefixes) == tolist(["198.51.100.0/28"]) && toset(r.destination_port_ranges) == toset(["22", "3389"])
    ])
    error_message = "SSH/RDP must be allowed from the given range only."
  }
}

run "app_reaches_only_private_endpoints" {
  command = plan

  module {
    source = "./modules/network"
  }

  assert {
    condition = alltrue([
      for r in azurerm_network_security_group.this["app"].security_rule :
      r.access == "Deny" || (r.direction == "Outbound" && r.destination_address_prefix == "10.10.2.0/24" && toset(r.destination_port_ranges) == toset(["443"]))
    ])
    error_message = "The app subnet may only open HTTPS to the private endpoint subnet."
  }
}

run "peering_and_flow_logs" {
  command = plan

  module {
    source = "./modules/network"
  }

  assert {
    condition     = !azurerm_virtual_network_peering.hub_to_spoke.allow_forwarded_traffic && !azurerm_virtual_network_peering.spoke_to_hub.allow_forwarded_traffic
    error_message = "Peerings must not accept forwarded traffic (no transit through the hub)."
  }

  assert {
    condition     = length(azurerm_network_watcher_flow_log.this) == 2 && alltrue([for f in azurerm_network_watcher_flow_log.this : f.enabled && f.traffic_analytics[0].enabled])
    error_message = "Both VNets need flow logs with traffic analytics."
  }

  assert {
    condition     = length(azurerm_private_dns_zone_virtual_network_link.this) == 4
    error_message = "Each private DNS zone must be linked to both VNets."
  }
}

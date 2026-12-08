# Hub and spoke networks. Nothing is reachable from the Internet: there is no
# public IP, subnets have no default outbound access, every subnet has an NSG
# that ends with an explicit deny, and PaaS services are reached through
# private endpoints in the hub.

locals {
  # Management access is opened only when source ranges are given.
  mgmt_rules = length(var.admin_source_cidrs) == 0 ? [] : [{
    name                    = "allow-admin-ssh-rdp"
    priority                = 100
    direction               = "Inbound"
    access                  = "Allow"
    protocol                = "Tcp"
    destination_port_ranges = ["22", "3389"]
    source_prefixes         = var.admin_source_cidrs
    destination_prefix      = var.hub_subnets.management
  }]

  nsg_rules = {
    management = local.mgmt_rules
    private_endpoints = [{
      name                    = "allow-spoke-app-https"
      priority                = 100
      direction               = "Inbound"
      access                  = "Allow"
      protocol                = "Tcp"
      destination_port_ranges = ["443"]
      source_prefixes         = [var.spoke_subnets.app]
      destination_prefix      = var.hub_subnets.private_endpoints
    }]
    app = [{
      name                    = "allow-app-to-private-endpoints"
      priority                = 100
      direction               = "Outbound"
      access                  = "Allow"
      protocol                = "Tcp"
      destination_port_ranges = ["443"]
      source_prefixes         = [var.spoke_subnets.app]
      destination_prefix      = var.hub_subnets.private_endpoints
    }]
  }

  subnets = {
    management        = { vnet = "hub", prefix = var.hub_subnets.management }
    private_endpoints = { vnet = "hub", prefix = var.hub_subnets.private_endpoints }
    app               = { vnet = "spoke", prefix = var.spoke_subnets.app }
  }
}

resource "azurerm_virtual_network" "hub" {
  name                = "vnet-hub-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.hub_address_space]
  tags                = var.tags
}

resource "azurerm_virtual_network" "spoke" {
  name                = "vnet-spoke-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  address_space       = [var.spoke_address_space]
  tags                = var.tags
}

resource "azurerm_subnet" "this" {
  for_each = local.subnets

  name                            = "snet-${replace(each.key, "_", "-")}"
  resource_group_name             = var.resource_group_name
  virtual_network_name            = each.value.vnet == "hub" ? azurerm_virtual_network.hub.name : azurerm_virtual_network.spoke.name
  address_prefixes                = [each.value.prefix]
  default_outbound_access_enabled = false

  # NSGs also apply to the private endpoints in this subnet.
  private_endpoint_network_policies = each.key == "private_endpoints" ? "NetworkSecurityGroupEnabled" : "Disabled"
}

resource "azurerm_network_security_group" "this" {
  for_each = local.subnets

  name                = "nsg-${replace(each.key, "_", "-")}-${var.name_suffix}"
  location            = var.location
  resource_group_name = var.resource_group_name
  tags                = var.tags

  dynamic "security_rule" {
    for_each = local.nsg_rules[each.key]
    content {
      name                         = security_rule.value.name
      priority                     = security_rule.value.priority
      direction                    = security_rule.value.direction
      access                       = security_rule.value.access
      protocol                     = security_rule.value.protocol
      source_port_range            = "*"
      destination_port_ranges      = security_rule.value.destination_port_ranges
      source_address_prefixes      = security_rule.value.source_prefixes
      destination_address_prefix   = security_rule.value.destination_prefix
    }
  }

  # Azure's default rules allow all traffic inside the VNet and to the Internet.
  # These two make the NSG deny by default in both directions.
  security_rule {
    name                       = "deny-all-inbound"
    priority                   = 4096
    direction                  = "Inbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }

  security_rule {
    name                       = "deny-all-outbound"
    priority                   = 4096
    direction                  = "Outbound"
    access                     = "Deny"
    protocol                   = "*"
    source_port_range          = "*"
    destination_port_range     = "*"
    source_address_prefix      = "*"
    destination_address_prefix = "*"
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = local.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

# Peering in both directions. No forwarded traffic and no gateway transit:
# there is no firewall or VPN gateway in this design yet.
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                         = "peer-hub-to-spoke"
  resource_group_name          = var.resource_group_name
  virtual_network_name         = azurerm_virtual_network.hub.name
  remote_virtual_network_id    = azurerm_virtual_network.spoke.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = false
  allow_gateway_transit        = false
}

resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                         = "peer-spoke-to-hub"
  resource_group_name          = var.resource_group_name
  virtual_network_name         = azurerm_virtual_network.spoke.name
  remote_virtual_network_id    = azurerm_virtual_network.hub.id
  allow_virtual_network_access = true
  allow_forwarded_traffic      = false
  use_remote_gateways          = false
}

# Private DNS zones so that the PaaS names resolve to private endpoint IPs
# from both networks.
resource "azurerm_private_dns_zone" "this" {
  for_each = toset(var.private_dns_zones)

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = {
    for pair in setproduct(var.private_dns_zones, ["hub", "spoke"]) :
    "${pair[0]}|${pair[1]}" => { zone = pair[0], vnet = pair[1] }
  }

  name                 = "link-${each.value.vnet}"
  private_dns_zone_id  = azurerm_private_dns_zone.this[each.value.zone].id
  virtual_network_id   = each.value.vnet == "hub" ? azurerm_virtual_network.hub.id : azurerm_virtual_network.spoke.id
  registration_enabled = false
  tags                 = var.tags
}

# NSG events and rule hit counters go to the central workspace.
resource "azurerm_monitor_diagnostic_setting" "nsg" {
  for_each = azurerm_network_security_group.this

  name                       = "nsg-to-log-analytics"
  target_resource_id         = each.value.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }
}

# VNet flow logs (NSG flow logs can no longer be created since June 2025).
# Azure creates one Network Watcher per region automatically, so this uses it
# instead of creating a second one, which Azure would refuse.
data "azurerm_network_watcher" "this" {
  name                = var.network_watcher_name
  resource_group_name = var.network_watcher_resource_group
}

resource "azurerm_network_watcher_flow_log" "this" {
  for_each = {
    hub   = azurerm_virtual_network.hub.id
    spoke = azurerm_virtual_network.spoke.id
  }

  name                 = "fl-${each.key}-${var.name_suffix}"
  network_watcher_name = data.azurerm_network_watcher.this.name
  resource_group_name  = data.azurerm_network_watcher.this.resource_group_name
  target_resource_id   = each.value
  storage_account_id   = var.flow_logs_storage_account_id
  enabled              = true
  version              = 2

  retention_policy {
    enabled = true
    days    = var.flow_log_retention_days
  }

  traffic_analytics {
    enabled               = true
    workspace_id          = var.log_analytics_workspace_guid
    workspace_region      = var.location
    workspace_resource_id = var.log_analytics_workspace_id
    interval_in_minutes   = 10
  }

  tags = var.tags
}

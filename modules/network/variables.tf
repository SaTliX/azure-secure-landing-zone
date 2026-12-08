variable "name_suffix" {
  description = "Suffix for resource names, e.g. slz-dev-chn."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the network resources."
  type        = string
}

variable "hub_address_space" {
  description = "Address space of the hub VNet."
  type        = string
}

variable "spoke_address_space" {
  description = "Address space of the spoke (workload) VNet."
  type        = string
}

variable "hub_subnets" {
  description = "Hub subnet prefixes."
  type = object({
    management        = string
    private_endpoints = string
  })
}

variable "spoke_subnets" {
  description = "Spoke subnet prefixes."
  type = object({
    app = string
  })
}

variable "admin_source_cidrs" {
  description = "Ranges allowed to reach the management subnet on 22/3389. Empty: no management access."
  type        = list(string)
}

variable "private_dns_zones" {
  description = "Private DNS zones for the private endpoints."
  type        = list(string)
}

variable "log_analytics_workspace_id" {
  description = "Resource ID of the central Log Analytics workspace."
  type        = string
}

variable "log_analytics_workspace_guid" {
  description = "Workspace (customer) ID, for traffic analytics."
  type        = string
}

variable "flow_logs_storage_account_id" {
  description = "Storage account that receives the VNet flow logs."
  type        = string
}

variable "flow_log_retention_days" {
  description = "Days to keep flow logs."
  type        = number
}

variable "network_watcher_name" {
  description = "Network Watcher that Azure created for this region."
  type        = string
}

variable "network_watcher_resource_group" {
  description = "Resource group of that Network Watcher."
  type        = string
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
}

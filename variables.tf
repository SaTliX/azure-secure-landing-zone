variable "subscription_id" {
  description = "Target subscription."
  type        = string

  validation {
    condition     = can(regex("^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", var.subscription_id))
    error_message = "subscription_id must be a subscription GUID."
  }
}

variable "project" {
  description = "Short project name used in resource names."
  type        = string
  default     = "slz"

  validation {
    condition     = can(regex("^[a-z][a-z0-9]{1,7}$", var.project))
    error_message = "project must be 2-8 lowercase letters or digits, starting with a letter."
  }
}

variable "environment" {
  description = "Environment name."
  type        = string
  default     = "dev"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be dev, test or prod."
  }
}

variable "location" {
  description = "Azure region. Limited to Switzerland so that data stays in the country."
  type        = string
  default     = "switzerlandnorth"

  validation {
    condition     = contains(["switzerlandnorth", "switzerlandwest"], var.location)
    error_message = "location must be switzerlandnorth or switzerlandwest."
  }
}

variable "owner" {
  description = "Team or person accountable for the resources (owner tag, required by policy)."
  type        = string

  validation {
    condition     = length(trimspace(var.owner)) > 0
    error_message = "owner must not be empty."
  }
}

variable "hub_address_space" {
  description = "Hub VNet address space."
  type        = string
  default     = "10.10.0.0/16"

  validation {
    condition     = can(cidrhost(var.hub_address_space, 0))
    error_message = "hub_address_space must be a CIDR block."
  }
}

variable "spoke_address_space" {
  description = "Spoke VNet address space. Must not overlap the hub, or peering fails."
  type        = string
  default     = "10.20.0.0/16"

  validation {
    condition     = can(cidrhost(var.spoke_address_space, 0))
    error_message = "spoke_address_space must be a CIDR block."
  }

  validation {
    # Same network address in either direction means one contains the other.
    condition = (
      cidrhost(var.spoke_address_space, 0) != cidrhost(var.hub_address_space, 0) &&
      cidrhost(format("%s/%s", cidrhost(var.spoke_address_space, 0), split("/", var.hub_address_space)[1]), 0) != cidrhost(var.hub_address_space, 0) &&
      cidrhost(format("%s/%s", cidrhost(var.hub_address_space, 0), split("/", var.spoke_address_space)[1]), 0) != cidrhost(var.spoke_address_space, 0)
    )
    error_message = "spoke_address_space overlaps hub_address_space."
  }
}

variable "admin_source_cidrs" {
  description = "Public ranges allowed to reach the management subnet on SSH/RDP. Empty (default): no management access from outside the VNets."
  type        = list(string)
  default     = []

  validation {
    condition = alltrue([
      for c in var.admin_source_cidrs :
      can(cidrhost(c, 0)) && tonumber(split("/", c)[1]) >= 24
    ])
    error_message = "admin_source_cidrs entries must be CIDR blocks no larger than /24 (0.0.0.0/0 and other wide ranges are refused)."
  }
}

variable "log_retention_days" {
  description = "Days to keep logs and flow logs."
  type        = number
  default     = 90

  validation {
    condition     = var.log_retention_days >= 90 && var.log_retention_days <= 730
    error_message = "log_retention_days must be between 90 and 730."
  }
}

variable "log_daily_quota_gb" {
  description = "Daily Log Analytics ingestion cap in GB (-1: no cap)."
  type        = number
  default     = 1
}

variable "policy_effect" {
  description = "Audit to report non-compliant resources, Deny to block them."
  type        = string
  default     = "Deny"

  validation {
    condition     = contains(["Audit", "Deny"], var.policy_effect)
    error_message = "policy_effect must be Audit or Deny."
  }
}

variable "network_watcher_name" {
  description = "Network Watcher that Azure creates automatically for the region."
  type        = string
  default     = null
}

variable "network_watcher_resource_group" {
  description = "Resource group of the automatic Network Watcher."
  type        = string
  default     = "NetworkWatcherRG"
}

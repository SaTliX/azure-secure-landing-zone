variable "name_suffix" {
  description = "Suffix for resource names, e.g. slz-dev-chn."
  type        = string
}

variable "storage_suffix" {
  description = "Lowercase alphanumeric suffix for globally unique storage account names."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "resource_group_name" {
  description = "Resource group for the logging resources."
  type        = string
}

variable "subscription_id" {
  description = "Subscription whose Activity Log is exported."
  type        = string
}

variable "retention_days" {
  description = "Days to keep logs in the workspace and flow logs in storage."
  type        = number
}

variable "daily_quota_gb" {
  description = "Daily ingestion cap in GB, so a noisy source cannot run up the bill (-1 for no cap)."
  type        = number
}

variable "tags" {
  description = "Tags applied to every resource."
  type        = map(string)
}

variable "resource_group_ids" {
  description = "Resource groups to protect, by short name."
  type        = map(string)
}

variable "allowed_locations" {
  description = "Regions where resources may be created."
  type        = list(string)
}

variable "enforcement_effect" {
  description = "Effect of the security policies: Audit reports, Deny blocks."
  type        = string
}

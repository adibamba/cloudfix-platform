variable "env" {
  description = "Environment name, e.g. dev or prod."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "rg_name" {
  description = "Resource group for the network resources."
  type        = string
}

variable "hub_cidr" {
  description = "Address space of the hub VNet."
  type        = string
  default     = "10.0.0.0/16"
}

variable "spoke_cidr" {
  description = "Address space of the app spoke VNet."
  type        = string
  default     = "10.1.0.0/16"
}

variable "tags" {
  description = "Tags applied to every taggable resource."
  type        = map(string)
}

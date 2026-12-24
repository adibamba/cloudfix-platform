variable "env" {
  description = "Environment name."
  type        = string
}

variable "location" {
  description = "Azure region for everything in this environment."
  type        = string
}

variable "allowed_locations" {
  description = "Regions allowed by policy."
  type        = list(string)
}

variable "owner" {
  description = "Value of the owner tag."
  type        = string
}

variable "alert_email" {
  description = "Receives budget and app alerts."
  type        = string
}

variable "pipeline_principal_id" {
  description = "Principal ID of id-github-cloudfix (filled in by scripts/bootstrap-oidc)."
  type        = string
}

variable "hub_cidr" {
  description = "Hub VNet address space."
  type        = string
}

variable "spoke_cidr" {
  description = "Spoke VNet address space."
  type        = string
}

variable "enable_budget" {
  description = "Create the monthly budget."
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Monthly budget amount."
  type        = number
  default     = 10
}

variable "budget_start_date" {
  description = "First day of a month, e.g. 2027-01-01T00:00:00Z."
  type        = string
}

variable "deploy_app" {
  description = "Deploy the Container Apps environment and app (Step 11)."
  type        = bool
  default     = false
}

variable "app_image" {
  description = "Initial container image, e.g. ghcr.io/<owner>/cloudfix-api:<sha>."
  type        = string
  default     = "ghcr.io/OWNER/cloudfix-api:latest"
}

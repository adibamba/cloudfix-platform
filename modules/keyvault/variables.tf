variable "env" {
  description = "Environment name."
  type        = string
}

variable "location" {
  description = "Azure region."
  type        = string
}

variable "rg_name" {
  description = "Resource group."
  type        = string
}

variable "suffix" {
  description = "Short random suffix that makes the vault name globally unique."
  type        = string
}

variable "deployer_principal_id" {
  description = "Object (principal) ID of the pipeline's managed identity."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace that receives the vault's audit logs."
  type        = string
}

variable "tags" {
  description = "Tags."
  type        = map(string)
}

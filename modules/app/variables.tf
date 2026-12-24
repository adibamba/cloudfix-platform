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

variable "apps_subnet_id" {
  description = "Delegated subnet for the Container Apps environment."
  type        = string
}

variable "log_analytics_workspace_id" {
  description = "Workspace for the environment's logs."
  type        = string
}

variable "key_vault_id" {
  description = "Vault the app may read secrets from."
  type        = string
}

variable "demo_secret_versionless_id" {
  description = "Key Vault secret the app receives as DEMO_API_KEY."
  type        = string
}

variable "action_group_id" {
  description = "Action group for the 5xx alert."
  type        = string
}

variable "image" {
  description = "First image to deploy. After that, the app pipeline updates the image (ignored here)."
  type        = string
}

variable "tags" {
  description = "Tags."
  type        = map(string)
}

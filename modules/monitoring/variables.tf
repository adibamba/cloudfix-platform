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

variable "daily_quota_gb" {
  description = "Log Analytics daily ingestion cap in GB."
  type        = number
  default     = 0.1
}

variable "alert_email" {
  description = "Email address that receives alerts."
  type        = string
}

variable "tags" {
  description = "Tags."
  type        = map(string)
}

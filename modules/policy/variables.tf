variable "env" {
  description = "Environment name."
  type        = string
}

variable "workload_rg_id" {
  description = "Resource group ID that the deny-public-IP and owner-tag policies apply to."
  type        = string
}

variable "allowed_locations" {
  description = "Regions resources may be created in."
  type        = list(string)
}

variable "enable_budget" {
  description = "Create the monthly budget (turn off if the subscription type does not support budgets)."
  type        = bool
  default     = true
}

variable "budget_amount" {
  description = "Monthly budget in the subscription's billing currency."
  type        = number
  default     = 10
}

variable "budget_start_date" {
  description = "First day of a month, RFC3339, e.g. 2027-01-01T00:00:00Z."
  type        = string
}

variable "alert_email" {
  description = "Email address for budget alerts."
  type        = string
}

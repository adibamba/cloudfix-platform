# Central logging with a hard daily cap, plus an email action group for alerts.

resource "azurerm_log_analytics_workspace" "law" {
  name                = "log-cloudfix-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  sku                 = "PerGB2018"
  retention_in_days   = 30
  daily_quota_gb      = var.daily_quota_gb # ingestion stops for the day when reached: protects the credit
  tags                = var.tags
}

resource "azurerm_monitor_action_group" "email" {
  name                = "ag-cloudfix-${var.env}"
  resource_group_name = var.rg_name
  short_name          = "cloudfix"
  tags                = var.tags

  email_receiver {
    name          = "owner"
    email_address = var.alert_email
  }
}

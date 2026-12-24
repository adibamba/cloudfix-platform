output "workspace_id" {
  description = "Log Analytics workspace resource ID."
  value       = azurerm_log_analytics_workspace.law.id
}

output "action_group_id" {
  description = "Action group that emails the owner."
  value       = azurerm_monitor_action_group.email.id
}

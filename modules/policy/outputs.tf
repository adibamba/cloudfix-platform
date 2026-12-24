output "deny_public_ip_assignment_id" {
  description = "Assignment ID of the deny-public-IP policy."
  value       = azurerm_resource_group_policy_assignment.deny_public_ip.id
}

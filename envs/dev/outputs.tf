output "resource_group" {
  description = "Workload resource group."
  value       = azurerm_resource_group.workload.name
}

output "key_vault_id" {
  description = "Key Vault ID."
  value       = module.keyvault.key_vault_id
}

output "app_url" {
  description = "API URL (empty until deploy_app = true)."
  value       = var.deploy_app ? module.app[0].app_url : ""
}

output "app_name" {
  description = "Container app name."
  value       = var.deploy_app ? module.app[0].app_name : ""
}

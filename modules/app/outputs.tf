output "app_name" {
  description = "Container app name, used by the app pipeline."
  value       = azurerm_container_app.api.name
}

output "app_url" {
  description = "Public HTTPS URL of the API."
  value       = "https://${azurerm_container_app.api.ingress[0].fqdn}"
}

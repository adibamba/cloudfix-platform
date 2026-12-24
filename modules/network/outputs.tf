output "hub_vnet_id" {
  description = "ID of the hub VNet."
  value       = azurerm_virtual_network.hub.id
}

output "spoke_vnet_id" {
  description = "ID of the app spoke VNet."
  value       = azurerm_virtual_network.spoke.id
}

output "apps_subnet_id" {
  description = "Delegated subnet for the Container Apps environment."
  value       = azurerm_subnet.apps.id
}

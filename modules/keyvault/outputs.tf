output "key_vault_id" {
  description = "Key Vault resource ID."
  value       = azurerm_key_vault.kv.id
}

output "demo_secret_versionless_id" {
  description = "Secret ID without a version, so the app always reads the latest value."
  value       = azurerm_key_vault_secret.demo.versionless_id
}

# Key Vault with the RBAC permission model (no access policies).
# Lab trade-offs (ADR 0006): public endpoint on (GitHub-hosted runners must reach it) and no purge
# protection (so teardown can remove it). Production: private endpoint + self-hosted runners, purge protection on.

data "azurerm_client_config" "current" {}

resource "azurerm_key_vault" "kv" {
  name                       = "kv-cloudfix-${var.env}-${var.suffix}" # 3-24 chars, globally unique
  location                   = var.location
  resource_group_name        = var.rg_name
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  #checkov:skip=CKV_AZURE_110:Lab only - purge protection off so the weekly teardown can remove the vault (ADR 0006)
  #checkov:skip=CKV_AZURE_42:Lab only - same reason as CKV_AZURE_110 (ADR 0006)
  purge_protection_enabled = false
  #checkov:skip=CKV_AZURE_109:Lab only - public endpoint so GitHub-hosted runners can write the demo secret (ADR 0006)
  #checkov:skip=CKV_AZURE_189:Lab only - same reason as CKV_AZURE_109 (ADR 0006)
  public_network_access_enabled = true
  #checkov:skip=CKV2_AZURE_32:Lab only - private endpoint listed as a production gap in the README
  tags = var.tags
}

# The pipeline identity may manage secrets in THIS vault only. A fixed principal ID (not "whoever runs
# Terraform") keeps plans from your laptop and from GitHub identical.
resource "azurerm_role_assignment" "deployer_secrets_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.deployer_principal_id
}

# RBAC changes take a minute to apply; without this pause the secret write can fail with 403.
resource "time_sleep" "rbac_propagation" {
  depends_on      = [azurerm_role_assignment.deployer_secrets_officer]
  create_duration = "60s"
}

resource "random_password" "demo" {
  length  = 32
  special = false
}

resource "azurerm_key_vault_secret" "demo" {
  name            = "demo-api-key"
  value           = random_password.demo.result
  key_vault_id    = azurerm_key_vault.kv.id
  content_type    = "text/plain"
  expiration_date = timeadd(timestamp(), "8760h") # one year
  depends_on      = [time_sleep.rbac_propagation]

  lifecycle {
    ignore_changes = [expiration_date] # timestamp() changes every run; set once
  }
}

# Send the vault's audit logs (who read which secret) to Log Analytics.
resource "azurerm_monitor_diagnostic_setting" "kv" {
  name                       = "diag-to-law"
  target_resource_id         = azurerm_key_vault.kv.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "audit"
  }
}

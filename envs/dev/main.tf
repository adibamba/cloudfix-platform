# Dev landing zone, deployed through a pull request and GitHub Actions
locals {
  tags = {
    owner       = var.owner
    project     = "cloudfix-platform"
    environment = var.env
    managed_by  = "terraform"
  }
}

resource "random_string" "suffix" {
  length  = 5
  upper   = false
  special = false
}

resource "azurerm_resource_group" "workload" {
  name     = "rg-cloudfix-${var.env}"
  location = var.location
  tags     = local.tags
}

module "network" {
  source     = "../../modules/network"
  env        = var.env
  location   = var.location
  rg_name    = azurerm_resource_group.workload.name
  hub_cidr   = var.hub_cidr
  spoke_cidr = var.spoke_cidr
  tags       = local.tags
}

module "monitoring" {
  source      = "../../modules/monitoring"
  env         = var.env
  location    = var.location
  rg_name     = azurerm_resource_group.workload.name
  alert_email = var.alert_email
  tags        = local.tags
}

module "keyvault" {
  source                     = "../../modules/keyvault"
  env                        = var.env
  location                   = var.location
  rg_name                    = azurerm_resource_group.workload.name
  suffix                     = random_string.suffix.result
  deployer_principal_id      = var.pipeline_principal_id
  log_analytics_workspace_id = module.monitoring.workspace_id
  tags                       = local.tags
}

module "policy" {
  source            = "../../modules/policy"
  env               = var.env
  workload_rg_id    = azurerm_resource_group.workload.id
  allowed_locations = var.allowed_locations
  enable_budget     = var.enable_budget
  budget_amount     = var.budget_amount
  budget_start_date = var.budget_start_date
  alert_email       = var.alert_email
}

module "app" {
  source                     = "../../modules/app"
  count                      = var.deploy_app ? 1 : 0 # turn on in Step 11, after the first image is pushed
  env                        = var.env
  location                   = var.location
  rg_name                    = azurerm_resource_group.workload.name
  apps_subnet_id             = module.network.apps_subnet_id
  log_analytics_workspace_id = module.monitoring.workspace_id
  key_vault_id               = module.keyvault.key_vault_id
  demo_secret_versionless_id = module.keyvault.demo_secret_versionless_id
  action_group_id            = module.monitoring.action_group_id
  image                      = var.app_image
  tags                       = local.tags
}

# Deliberately insecure: public network access on a storage account
resource "azurerm_storage_account" "bad" {
  name                          = "stcloudfixbad${random_string.suffix.result}"
  resource_group_name           = azurerm_resource_group.workload.name
  location                      = var.location
  account_tier                  = "Standard"
  account_replication_type      = "LRS"
  public_network_access_enabled = true
  tags                          = local.tags
}

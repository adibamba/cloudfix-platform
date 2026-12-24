# State lives in Azure Storage, created by scripts/bootstrap-state.ps1 (which fills in the account name).
# Locking: Terraform takes a lease on the state blob during plan/apply, so two runs can't collide.
terraform {
  backend "azurerm" {
    resource_group_name  = "rg-cloudfix-tfstate"
    storage_account_name = "REPLACE_WITH_STATE_ACCOUNT"
    container_name       = "tfstate"
    key                  = "prod.tfstate"
    use_azuread_auth     = true # Entra ID instead of storage keys (shared keys are disabled)
  }
}

terraform {
  required_version = ">= 1.6.0"

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}

# Sign-in comes from the environment, never from this file:
#   laptop   -> `az login` (Azure CLI)
#   pipeline -> ARM_USE_OIDC=true + ARM_CLIENT_ID / ARM_TENANT_ID / ARM_SUBSCRIPTION_ID
provider "azurerm" {
  features {
    key_vault {
      purge_soft_delete_on_destroy    = true # lab: lets teardown + rebuild reuse names
      recover_soft_deleted_key_vaults = true
    }
    resource_group {
      prevent_deletion_if_contains_resources = false # the Container Apps infra RG is cleaned up by Azure
    }
  }
  storage_use_azuread = true
}

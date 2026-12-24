# The FastAPI service on Azure Container Apps, inside the spoke subnet.
# Terraform owns the infrastructure; the app pipeline owns the image version (ADR 0008).

resource "azurerm_container_app_environment" "env" {
  name                               = "cae-cloudfix-${var.env}"
  location                           = var.location
  resource_group_name                = var.rg_name
  log_analytics_workspace_id         = var.log_analytics_workspace_id
  infrastructure_subnet_id           = var.apps_subnet_id
  infrastructure_resource_group_name = "rg-cloudfix-aca-infra-${var.env}" # platform-managed: holds its load balancer
  tags                               = var.tags

  workload_profile {
    name                  = "Consumption"
    workload_profile_type = "Consumption"
  }
}

# The app's own identity. It can read secrets from this vault and nothing else.
resource "azurerm_user_assigned_identity" "app" {
  name                = "id-cloudfix-api-${var.env}"
  location            = var.location
  resource_group_name = var.rg_name
  tags                = var.tags
}

resource "azurerm_role_assignment" "app_kv_reader" {
  scope                = var.key_vault_id
  role_definition_name = "Key Vault Secrets User"
  principal_id         = azurerm_user_assigned_identity.app.principal_id
}

resource "azurerm_container_app" "api" {
  name                         = "ca-cloudfix-api-${var.env}"
  container_app_environment_id = azurerm_container_app_environment.env.id
  resource_group_name          = var.rg_name
  revision_mode                = "Single"
  workload_profile_name        = "Consumption"
  tags                         = var.tags

  identity {
    type         = "UserAssigned"
    identity_ids = [azurerm_user_assigned_identity.app.id]
  }

  # The secret value never appears in code or state of the app: Container Apps fetches it from Key Vault.
  secret {
    name                = "demo-api-key"
    key_vault_secret_id = var.demo_secret_versionless_id
    identity            = azurerm_user_assigned_identity.app.id
  }

  ingress {
    external_enabled = true
    target_port      = 8000
    transport        = "auto"
    traffic_weight {
      latest_revision = true
      percentage      = 100
    }
  }

  template {
    min_replicas = 0 # scale to zero when idle
    max_replicas = 1

    container {
      name   = "api"
      image  = var.image
      cpu    = 0.25
      memory = "0.5Gi"

      env {
        name  = "APP_ENV"
        value = var.env
      }
      env {
        name        = "DEMO_API_KEY"
        secret_name = "demo-api-key"
      }

      liveness_probe {
        transport = "HTTP"
        port      = 8000
        path      = "/health"
      }
    }
  }

  lifecycle {
    ignore_changes = [template[0].container[0].image]
  }

  depends_on = [azurerm_role_assignment.app_kv_reader]
}

# Email when the app returns server errors.
resource "azurerm_monitor_metric_alert" "api_5xx" {
  name                = "alert-cloudfix-api-5xx-${var.env}"
  resource_group_name = var.rg_name
  scopes              = [azurerm_container_app.api.id]
  description         = "CloudFix API returned 5xx responses."
  severity            = 2
  frequency           = "PT5M"
  window_size         = "PT15M"
  tags                = var.tags

  criteria {
    metric_namespace = "Microsoft.App/containerApps"
    metric_name      = "Requests"
    aggregation      = "Total"
    operator         = "GreaterThan"
    threshold        = 0

    dimension {
      name     = "statusCodeCategory"
      operator = "Include"
      values   = ["5xx"]
    }
  }

  action {
    action_group_id = var.action_group_id
  }
}

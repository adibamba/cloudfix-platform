# Guardrails: policy is checked by Azure itself, so it also stops changes that bypass the pipeline.

data "azurerm_subscription" "current" {}

# 1) Only allowed regions, for the whole subscription.
data "azurerm_policy_definition" "allowed_locations" {
  display_name = "Allowed locations"
}

resource "azurerm_subscription_policy_assignment" "allowed_locations" {
  name                 = "cloudfix-allowed-locations-${var.env}"
  display_name         = "CloudFix: allowed locations (${var.env})"
  policy_definition_id = data.azurerm_policy_definition.allowed_locations.id
  subscription_id      = data.azurerm_subscription.current.id
  parameters = jsonencode({
    listOfAllowedLocations = { value = var.allowed_locations }
  })
  non_compliance_message {
    content = "CloudFix only deploys to: ${join(", ", var.allowed_locations)}."
  }
}

# 2) No public IPs in the workload resource group.
# Assigned to the workload RG, not the subscription: Container Apps creates its own load balancer
# and public IP in a separate, platform-managed resource group, and a subscription-wide deny would block it.
resource "azurerm_policy_definition" "deny_public_ip" {
  name         = "cloudfix-deny-public-ip-${var.env}"
  display_name = "CloudFix: deny public IP addresses (${var.env})"
  policy_type  = "Custom"
  mode         = "All"
  policy_rule = jsonencode({
    "if"   = { field = "type", equals = "Microsoft.Network/publicIPAddresses" }
    "then" = { effect = "deny" }
  })
}

resource "azurerm_resource_group_policy_assignment" "deny_public_ip" {
  name                 = "cloudfix-deny-public-ip"
  display_name         = "CloudFix: deny public IP addresses"
  resource_group_id    = var.workload_rg_id
  policy_definition_id = azurerm_policy_definition.deny_public_ip.id
  non_compliance_message {
    content = "Public IPs are not allowed in the CloudFix workload. Expose apps through Container Apps ingress."
  }
}

# 3) Every resource in the workload RG must carry an owner tag.
data "azurerm_policy_definition" "require_tag" {
  display_name = "Require a tag on resources"
}

resource "azurerm_resource_group_policy_assignment" "require_owner_tag" {
  name                 = "cloudfix-require-owner-tag"
  display_name         = "CloudFix: require an owner tag"
  resource_group_id    = var.workload_rg_id
  policy_definition_id = data.azurerm_policy_definition.require_tag.id
  parameters = jsonencode({
    tagName = { value = "owner" }
  })
}

# 4) Budget with email alerts. Some student or sponsored subscriptions don't support budgets:
#    if apply fails here, set enable_budget = false, create the alert in Cost Management by hand,
#    and write it up in docs/troubleshooting.md.
resource "azurerm_consumption_budget_subscription" "monthly" {
  count           = var.enable_budget ? 1 : 0
  name            = "budget-cloudfix-${var.env}"
  subscription_id = data.azurerm_subscription.current.id
  amount          = var.budget_amount
  time_grain      = "Monthly"

  time_period {
    start_date = var.budget_start_date # must be the first day of a month
  }

  notification {
    enabled        = true
    threshold      = 50
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }

  notification {
    enabled        = true
    threshold      = 80
    operator       = "GreaterThan"
    threshold_type = "Actual"
    contact_emails = [var.alert_email]
  }

  lifecycle {
    ignore_changes = [time_period] # Azure rewrites the dates; don't fight it
  }
}

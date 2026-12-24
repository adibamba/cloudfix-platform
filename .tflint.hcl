config {
  call_module_type = "local"
}

plugin "terraform" {
  enabled = true
  preset  = "recommended"
}

plugin "azurerm" {
  enabled = true
  version = "0.33.0" # check https://github.com/terraform-linters/tflint-ruleset-azurerm/releases for the latest
  source  = "github.com/terraform-linters/tflint-ruleset-azurerm"
}

# Lab decision (ADR 0006): the whole environment is destroyed and rebuilt to save credit,
# so prevent_destroy would block the teardown workflow. Production would turn this back on.
rule "azurerm_resources_missing_prevent_destroy" {
  enabled = false
}

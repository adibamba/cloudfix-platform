# Non-secret settings for prod. Same code as dev, different values.
env               = "prod"
location          = "westeurope"
allowed_locations = ["westeurope"]
owner             = "abdoulie"
alert_email       = "you@example.com" # change me

pipeline_principal_id = "REPLACE_WITH_PIPELINE_PRINCIPAL_ID" # written by scripts/bootstrap-oidc

hub_cidr   = "10.10.0.0/16"
spoke_cidr = "10.11.0.0/16"

enable_budget     = false # one subscription budget is enough; dev creates it
budget_start_date = "2027-01-01T00:00:00Z"

deploy_app = false
app_image  = "ghcr.io/adibamba/cloudfix-api:latest"

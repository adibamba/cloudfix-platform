# Non-secret settings for dev. Terraform loads terraform.tfvars automatically.
env               = "dev"
location          = "westeurope" # must also be in allowed_locations
allowed_locations = ["westeurope"]
owner             = "abdoulie"
alert_email       = "you@example.com" # change me

pipeline_principal_id = "REPLACE_WITH_PIPELINE_PRINCIPAL_ID" # written by scripts/bootstrap-oidc

hub_cidr   = "10.0.0.0/16"
spoke_cidr = "10.1.0.0/16"

enable_budget     = true
budget_amount     = 10
budget_start_date = "2027-01-01T00:00:00Z"

# Step 11: push the first image, then set these two and open a pull request
deploy_app = false
app_image  = "ghcr.io/adibamba/cloudfix-api:latest"

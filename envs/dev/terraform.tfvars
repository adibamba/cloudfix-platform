# Non-secret settings for dev. Terraform loads terraform.tfvars automatically.
env               = "dev"
location          = "eastus" # must also be in allowed_locations
allowed_locations = ["eastus"]
owner             = "abdoulie"
alert_email       = "adibamba88@outlook.com" # change me

pipeline_principal_id = "133fdc8a-4492-4121-95a4-e87d2ff15d40" # written by scripts/bootstrap-oidc

hub_cidr   = "10.0.0.0/16"
spoke_cidr = "10.1.0.0/16"

enable_budget     = true
budget_amount     = 10
budget_start_date = "2027-01-01T00:00:00Z"

# Step 11: push the first image, then set these two and open a pull request
deploy_app = false
app_image  = "ghcr.io/adibamba/cloudfix-api:latest"

#!/usr/bin/env bash
# Step 3: managed identity for GitHub Actions (OIDC), roles, GitHub variables and environments.
# Usage (repo root, after `az login` and `gh auth login`):
#   ./scripts/bootstrap-oidc.sh adibamba/cloudfix-platform stcloudfixtf12345 [eastus]
set -euo pipefail

REPO="$1"; STATE_SA="$2"; LOC="${3:-eastus}"
RG="rg-cloudfix-cicd"; ID_NAME="id-github-cloudfix"
SUB_ID=$(az account show --query id -o tsv)
TENANT_ID=$(az account show --query tenantId -o tsv)

az group create -n "$RG" -l "$LOC" --tags owner=cloudfix purpose=cicd >/dev/null
az identity create -n "$ID_NAME" -g "$RG" --tags owner=cloudfix >/dev/null
CLIENT_ID=$(az identity show -n "$ID_NAME" -g "$RG" --query clientId -o tsv)
PRINCIPAL_ID=$(az identity show -n "$ID_NAME" -g "$RG" --query principalId -o tsv)

# Immutable subject format (repos created after 15 July 2026): repo:owner@ownerId/repo@repoId:...
OWNER="${REPO%%/*}"; NAME="${REPO#*/}"
OWNER_ID=$(gh api "repos/$REPO" --jq .owner.id)
REPO_ID=$(gh api "repos/$REPO" --jq .id)
PREFIX="repo:${OWNER}@${OWNER_ID}/${NAME}@${REPO_ID}"

for pair in "gh-main:ref:refs/heads/main" "gh-pr:pull_request" \
            "gh-dev:environment:dev" "gh-prod:environment:prod"; do
  name="${pair%%:*}"; subject="${PREFIX}:${pair#*:}"
  verb=create
  az identity federated-credential show -g "$RG" --identity-name "$ID_NAME" -n "$name" >/dev/null 2>&1 && verb=update
  az identity federated-credential "$verb" -g "$RG" --identity-name "$ID_NAME" \
    --name "$name" --issuer https://token.actions.githubusercontent.com \
    --subject "$subject" --audiences api://AzureADTokenExchange >/dev/null
  echo "trust  $subject ($verb)"
done

echo "Waiting 30 s for the identity to replicate..."; sleep 30

for role in "Contributor" "Resource Policy Contributor" "Role Based Access Control Administrator"; do
  az role assignment create --role "$role" --assignee-object-id "$PRINCIPAL_ID" \
    --assignee-principal-type ServicePrincipal --scope "/subscriptions/$SUB_ID" >/dev/null
  echo "role   $role (subscription)"
done
SA_ID=$(az storage account list --query "[?name=='$STATE_SA'].id | [0]" -o tsv)
az role assignment create --role "Storage Blob Data Contributor" --assignee-object-id "$PRINCIPAL_ID" \
  --assignee-principal-type ServicePrincipal --scope "$SA_ID" >/dev/null
echo "role   Storage Blob Data Contributor (state account)"

for e in dev prod; do
  sed -i.bak "s/REPLACE_WITH_PIPELINE_PRINCIPAL_ID/$PRINCIPAL_ID/" "envs/$e/terraform.tfvars" && rm "envs/$e/terraform.tfvars.bak"
done

gh variable set AZURE_CLIENT_ID --repo "$REPO" --body "$CLIENT_ID"
gh variable set AZURE_TENANT_ID --repo "$REPO" --body "$TENANT_ID"
gh variable set AZURE_SUBSCRIPTION_ID --repo "$REPO" --body "$SUB_ID"

MY_ID=$(gh api user --jq .id)
echo '{}' | gh api --method PUT "repos/$REPO/environments/dev" --input - >/dev/null
echo "{\"reviewers\":[{\"type\":\"User\",\"id\":$MY_ID}]}" | gh api --method PUT "repos/$REPO/environments/prod" --input - >/dev/null

echo; echo "Done. Identity client ID: $CLIENT_ID"
echo "Next: push the repo, then run the whoami workflow from the Actions tab."

#!/usr/bin/env bash
# Step 2: creates the Terraform state storage and writes its name into envs/*/backend.tf.
# Usage (repo root, after `az login`):  ./scripts/bootstrap-state.sh westeurope
set -euo pipefail

LOC="${1:-westeurope}"
RG="rg-cloudfix-tfstate"
SA="stcloudfixtf$RANDOM"

echo "Subscription: $(az account show --query name -o tsv)"
az group create -n "$RG" -l "$LOC" --tags owner=cloudfix purpose=tfstate >/dev/null
az storage account create -n "$SA" -g "$RG" -l "$LOC" \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false \
  --tags owner=cloudfix purpose=tfstate >/dev/null
az storage account blob-service-properties update -n "$SA" -g "$RG" --enable-versioning true >/dev/null

SA_ID=$(az storage account show -n "$SA" -g "$RG" --query id -o tsv)
ME=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --role "Storage Blob Data Contributor" --assignee-object-id "$ME" \
  --assignee-principal-type User --scope "$SA_ID" >/dev/null

echo "Waiting 60 s for the role assignment to take effect..."
sleep 60
az storage container create -n tfstate --account-name "$SA" --auth-mode login >/dev/null

for e in dev prod; do
  sed -i.bak "s/REPLACE_WITH_STATE_ACCOUNT/$SA/" "envs/$e/backend.tf" && rm "envs/$e/backend.tf.bak"
done

echo
echo "State storage ready: $SA"
echo "Next: cd envs/dev && terraform init"
echo "Save for later: STATE_SA=$SA  STATE_SA_ID=$SA_ID"

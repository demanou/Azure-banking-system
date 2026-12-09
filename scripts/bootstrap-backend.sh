#!/usr/bin/env bash
# One-time setup for GitHub Actions -> Azure with OIDC and a remote Terraform state.
# Run it in Azure Cloud Shell (Bash) or any shell with the Azure CLI logged in (az login).
# It creates:
#   1. a resource group + storage account + blob container for the Terraform state
#   2. a Microsoft Entra app + service principal used by GitHub Actions
#   3. a federated credential: only workflows of YOUR repo on the main branch can log in
#   4. role assignments: Contributor on the subscription, Storage Blob Data Contributor on the state account
set -euo pipefail

# ----------- EDIT THESE -----------
GITHUB_REPO="demanou/Azure-banking-system"   # owner/repo on GitHub
GITHUB_BRANCH="main"
LOCATION="canadacentral"
STATE_RG="rg-dnag-tfstate"
STATE_CONTAINER="tfstate"
APP_NAME="github-actions-azure-banking-system"
# ----------------------------------

SUBSCRIPTION_ID=$(az account show --query id -o tsv)
TENANT_ID=$(az account show --query tenantId -o tsv)
STATE_SA="dnagtfstate$(openssl rand -hex 3)"   # must be globally unique, 3-24 lowercase chars

echo ">> Registering resource providers used by the project"
for ns in Microsoft.Storage Microsoft.Network Microsoft.Compute Microsoft.SqlVirtualMachine; do
  az provider register --namespace "$ns" --output none
done

echo ">> State storage: $STATE_RG / $STATE_SA / $STATE_CONTAINER"
az group create --name "$STATE_RG" --location "$LOCATION" --output none
az storage account create --name "$STATE_SA" --resource-group "$STATE_RG" --location "$LOCATION" \
  --sku Standard_LRS --kind StorageV2 --min-tls-version TLS1_2 \
  --allow-blob-public-access false --allow-shared-key-access false --output none
SA_ID=$(az storage account show --name "$STATE_SA" --resource-group "$STATE_RG" --query id -o tsv)
az storage account blob-service-properties update --account-name "$STATE_SA" --resource-group "$STATE_RG" \
  --enable-versioning true --output none   # keeps older state versions

echo ">> Entra app + service principal for GitHub Actions"
APP_ID=$(az ad app create --display-name "$APP_NAME" --query appId -o tsv)
az ad sp create --id "$APP_ID" --output none || true
SP_ID=$(az ad sp show --id "$APP_ID" --query id -o tsv)

echo ">> Federated credential for repo:$GITHUB_REPO:ref:refs/heads/$GITHUB_BRANCH"
az ad app federated-credential create --id "$APP_ID" --parameters "{
  \"name\": \"github-${GITHUB_BRANCH}\",
  \"issuer\": \"https://token.actions.githubusercontent.com\",
  \"subject\": \"repo:${GITHUB_REPO}:ref:refs/heads/${GITHUB_BRANCH}\",
  \"audiences\": [\"api://AzureADTokenExchange\"]
}" --output none

echo ">> Role assignments"
az role assignment create --assignee-object-id "$SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Contributor" --scope "/subscriptions/$SUBSCRIPTION_ID" --output none
az role assignment create --assignee-object-id "$SP_ID" --assignee-principal-type ServicePrincipal \
  --role "Storage Blob Data Contributor" --scope "$SA_ID" --output none
# You (the person running this) also need blob access to create the container and run Terraform locally
ME=$(az ad signed-in-user show --query id -o tsv)
az role assignment create --assignee-object-id "$ME" --assignee-principal-type User \
  --role "Storage Blob Data Contributor" --scope "$SA_ID" --output none

echo ">> Waiting for role propagation, then creating the container"
sleep 60
az storage container create --name "$STATE_CONTAINER" --account-name "$STATE_SA" --auth-mode login --output none

cat <<EOF

=====================================================================
Done. In GitHub: Settings > Secrets and variables > Actions

Secrets:
  AZURE_CLIENT_ID        = $APP_ID
  AZURE_TENANT_ID        = $TENANT_ID
  AZURE_SUBSCRIPTION_ID  = $SUBSCRIPTION_ID
  ADMIN_SSH_PUBLIC_KEY   = (content of your ~/.ssh/id_ed25519.publs -a
  )

Variables:
  TFSTATE_RESOURCE_GROUP  = $STATE_RG
  TFSTATE_STORAGE_ACCOUNT = $STATE_SA
  TFSTATE_CONTAINER       = $STATE_CONTAINER
=====================================================================
EOF

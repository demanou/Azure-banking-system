# Remote state in Azure Storage (created once by scripts/bootstrap-backend.sh).
# Partial configuration: resource group, storage account, container and key are
# passed at init time (-backend-config), by the GitHub workflow or by you locally:
#
#   terraform init \
#     -backend-config="resource_group_name=rg-dnag-tfstate" \
#     -backend-config="storage_account_name=<your storage account>" \
#     -backend-config="container_name=tfstate" \
#     -backend-config="key=azure-banking-system.tfstate"
#
# To only check the code locally without the backend: terraform init -backend=false
terraform {
  backend "azurerm" {
    use_azuread_auth = true # Microsoft Entra ID auth to the blob (no storage access key)
  }
}

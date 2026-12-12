terraform {
  backend "azurerm" {
    resource_group_name  = "tfstaten10038841RG"
    storage_account_name = "tfstaten10038841sa"
    container_name       = "tfstatefiles"
    key                  = "8841-automation.tfstate"

    use_cli          = true
    use_azuread_auth = true
  }
}

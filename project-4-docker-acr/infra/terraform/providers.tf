terraform {
  required_version = ">= 1.6"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.0"
    }
  }
  # For a team setup, store state in an Azure Storage account:
  # backend "azurerm" {
  #   resource_group_name  = "rg-tfstate"
  #   storage_account_name = "<unique>"
  #   container_name       = "tfstate"
  #   key                  = "az400-p4.tfstate"
  # }
}

provider "azurerm" {
  features {}
  # azurerm 4.x needs the subscription. Set ARM_SUBSCRIPTION_ID or fill this in.
  subscription_id = var.subscription_id
}

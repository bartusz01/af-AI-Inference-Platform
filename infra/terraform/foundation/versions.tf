terraform {
  required_version = ">= 1.9.0"

  # Partial configuration: supply the rest with
  #   terraform init -backend-config=../backend.hcl -backend-config="key=foundation.tfstate"
  backend "azurerm" {}

  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.30"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "azurerm" {
  subscription_id = var.subscription_id

  # Shared key access is disabled on the storage account, so use Azure AD for
  # storage data-plane calls.
  storage_use_azuread = true

  features {}
}

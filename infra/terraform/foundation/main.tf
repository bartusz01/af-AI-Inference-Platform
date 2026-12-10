# Foundation layer: resources that outlive a single AKS session.
#
# Rough monthly cost per resource (UNVERIFIED estimates, check the Azure pricing page):
#   - Resource group:        free
#   - ACR Basic:             ~5 USD/month
#   - Key Vault standard:    ~0 USD/month (pay per operation, negligible here)
#   - Storage account LRS:   ~0.02 USD per GB-month; ~50 GB of weights is ~1 USD/month

data "azurerm_client_config" "current" {}

data "azurerm_subscription" "current" {}

check "subscription_matches" {
  assert {
    condition     = data.azurerm_subscription.current.subscription_id == var.subscription_id
    error_message = "The provider's subscription differs from var.subscription_id."
  }
}

locals {
  tags = {
    project = "afinf"
    layer   = "foundation"
  }
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "foundation" {
  name     = "rg-afinf-foundation"
  location = var.location
  tags     = local.tags

  lifecycle {
    precondition {
      condition     = data.azurerm_subscription.current.subscription_id == var.subscription_id
      error_message = "The provider's subscription differs from var.subscription_id."
    }
  }
}

resource "azurerm_container_registry" "acr" {
  name                = "acrafinf${random_string.suffix.result}"
  resource_group_name = azurerm_resource_group.foundation.name
  location            = azurerm_resource_group.foundation.location
  sku                 = "Basic"
  admin_enabled       = false
  tags                = local.tags
}

resource "azurerm_key_vault" "kv" {
  name                       = "kv-afinf-${random_string.suffix.result}"
  resource_group_name        = azurerm_resource_group.foundation.name
  location                   = azurerm_resource_group.foundation.location
  tenant_id                  = data.azurerm_client_config.current.tenant_id
  sku_name                   = "standard"
  rbac_authorization_enabled = true
  soft_delete_retention_days = 7
  purge_protection_enabled   = false
  tags                       = local.tags
}

resource "azurerm_role_assignment" "kv_secrets_officer" {
  scope                = azurerm_key_vault.kv.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = data.azurerm_client_config.current.object_id
}

resource "azurerm_storage_account" "weights" {
  name                            = "stafinfmodels${random_string.suffix.result}"
  resource_group_name             = azurerm_resource_group.foundation.name
  location                        = azurerm_resource_group.foundation.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  shared_access_key_enabled       = false
  allow_nested_items_to_be_public = false
  min_tls_version                 = "TLS1_2"
  tags                            = local.tags
}

resource "azurerm_storage_container" "models" {
  name                  = "models"
  storage_account_id    = azurerm_storage_account.weights.id
  container_access_type = "private"
}

resource "azurerm_role_assignment" "weights_blob_contributor" {
  scope                = azurerm_storage_account.weights.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}

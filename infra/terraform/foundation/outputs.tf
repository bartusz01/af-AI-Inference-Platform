output "resource_group_name" {
  description = "Foundation resource group name."
  value       = azurerm_resource_group.foundation.name
}

output "acr_id" {
  description = "Container registry resource ID."
  value       = azurerm_container_registry.acr.id
}

output "acr_name" {
  description = "Container registry name."
  value       = azurerm_container_registry.acr.name
}

output "acr_login_server" {
  description = "Container registry login server."
  value       = azurerm_container_registry.acr.login_server
}

output "key_vault_id" {
  description = "Key Vault resource ID."
  value       = azurerm_key_vault.kv.id
}

output "key_vault_name" {
  description = "Key Vault name."
  value       = azurerm_key_vault.kv.name
}

output "key_vault_uri" {
  description = "Key Vault URI."
  value       = azurerm_key_vault.kv.vault_uri
}

output "weights_storage_account_id" {
  description = "Model weights storage account resource ID."
  value       = azurerm_storage_account.weights.id
}

output "weights_storage_account_name" {
  description = "Model weights storage account name."
  value       = azurerm_storage_account.weights.name
}

output "weights_container_name" {
  description = "Blob container holding model weights."
  value       = azurerm_storage_container.models.name
}

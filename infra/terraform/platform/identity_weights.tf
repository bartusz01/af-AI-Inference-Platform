# Identity for the model-weights download Job (workload identity, no keys).
# The Job's ServiceAccount inference/model-weights is trusted by the AKS OIDC issuer and
# the identity may only read blobs in the foundation weights storage account.

variable "weights_storage_account_id" {
  description = "Resource ID of the foundation weights storage account (output weights_storage_account_id of the foundation layer)."
  type        = string
}

resource "azurerm_user_assigned_identity" "weights" {
  name                = "uai-afinf-weights"
  resource_group_name = azurerm_resource_group.platform.name
  location            = azurerm_resource_group.platform.location
  tags                = local.tags
}

resource "azurerm_federated_identity_credential" "weights" {
  name                = "fic-afinf-weights"
  resource_group_name = azurerm_resource_group.platform.name
  parent_id           = azurerm_user_assigned_identity.weights.id
  issuer              = azurerm_kubernetes_cluster.aks.oidc_issuer_url
  subject             = "system:serviceaccount:inference:model-weights"
  audience            = ["api://AzureADTokenExchange"]
}

resource "azurerm_role_assignment" "weights_blob_reader" {
  scope                = var.weights_storage_account_id
  role_definition_name = "Storage Blob Data Reader"
  principal_id         = azurerm_user_assigned_identity.weights.principal_id
}

output "weights_identity_client_id" {
  description = "Client id of uai-afinf-weights. Goes into the azure.workload.identity/client-id annotation of the model-weights ServiceAccount (aks overlay)."
  value       = azurerm_user_assigned_identity.weights.client_id
}

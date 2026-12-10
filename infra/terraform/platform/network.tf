resource "azurerm_virtual_network" "platform" {
  name                = "vnet-afinf-platform"
  resource_group_name = azurerm_resource_group.platform.name
  location            = azurerm_resource_group.platform.location
  address_space       = ["10.10.0.0/16"]
  tags                = local.tags
}

# Node subnet. Pods use the overlay network (pod_cidr in aks.tf), not this range.
resource "azurerm_subnet" "nodes" {
  name                 = "snet-nodes"
  resource_group_name  = azurerm_resource_group.platform.name
  virtual_network_name = azurerm_virtual_network.platform.name
  address_prefixes     = ["10.10.0.0/24"]
}

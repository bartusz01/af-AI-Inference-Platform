resource "azurerm_kubernetes_cluster" "aks" {
  name                = "afinf-aks"
  resource_group_name = azurerm_resource_group.platform.name
  location            = azurerm_resource_group.platform.location
  dns_prefix          = "afinf-aks"
  sku_tier            = "Free"
  kubernetes_version  = var.kubernetes_version
  tags                = local.tags

  # No automatic upgrades of any kind: they need surge capacity (see main.tf).
  # automatic_upgrade_channel = "none"
  node_os_upgrade_channel = "None"

  oidc_issuer_enabled       = true
  workload_identity_enabled = true

  identity {
    type = "SystemAssigned"
  }

  default_node_pool {
    name                 = "system"
    vm_size              = var.single_pool_fallback ? var.fallback_vm_size : var.system_vm_size
    node_count           = var.single_pool_fallback ? 1 : var.system_node_count
    auto_scaling_enabled = false
    os_disk_size_gb      = 64
    zones                = local.zones
    vnet_subnet_id       = azurerm_subnet.nodes.id

    # Not tainted: Argo CD and KEDA must be able to run here.
    only_critical_addons_enabled = false
  }

  # Azure CNI Overlay with the Cilium data plane and Cilium network policy.
  # Cilium is chosen over Calico because on AKS it is the Azure-supported
  # engine that pairs with Overlay (eBPF data plane, no kube-proxy, no
  # separate policy daemon), which keeps per-node overhead low on 2-vCPU
  # nodes. Calico would work too but adds calico-node/typha on every node.
  network_profile {
    network_plugin      = "azure"
    network_plugin_mode = "overlay"
    network_data_plane  = "cilium"
    network_policy      = "cilium"
    pod_cidr            = "192.168.0.0/16"
    service_cidr        = "10.20.0.0/16"
    dns_service_ip      = "10.20.0.10"
    load_balancer_sku   = "standard"
  }

  api_server_access_profile {
    authorized_ip_ranges = var.api_server_authorized_ip_ranges
  }

  key_vault_secrets_provider {
    secret_rotation_enabled = false
  }

  # No oms_agent / monitor_metrics blocks: no Log Analytics, no Azure Monitor.

  lifecycle {
    precondition {
      condition     = local.total_vcpus + local.gpu_vcpus <= var.max_total_vcpus || var.allow_exceed_quota_check
      error_message = "Total node vCPUs (all pools, including the GPU pool at its max size when enable_gpu_pool = true) exceed the 4-vCPU free-trial quota. The GPU pool cannot be applied on this subscription. Use var.allow_exceed_quota_check = true for `terraform plan` only, never for apply."
    }
  }
}

# Inference pool: labelled and tainted like a GPU pool would be, so workloads
# practise the same nodeSelector + toleration pattern.
resource "azurerm_kubernetes_cluster_node_pool" "infer" {
  count = var.single_pool_fallback ? 0 : 1

  name                  = "infer"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  mode                  = "User"
  vm_size               = var.infer_vm_size
  node_count            = var.infer_node_count
  auto_scaling_enabled  = false
  os_disk_size_gb       = 64
  zones                 = local.zones
  vnet_subnet_id        = azurerm_subnet.nodes.id
  tags                  = local.tags

  node_labels = {
    workload = "inference"
  }
  node_taints = ["workload=inference:NoSchedule"]

  lifecycle {
    precondition {
      condition     = local.total_vcpus <= var.max_total_vcpus
      error_message = "Total node vCPUs (node count x vCPUs per node, all pools) exceed the 4-vCPU free-trial quota."
    }
  }
}

resource "azurerm_role_assignment" "kubelet_acr_pull" {
  scope                            = var.acr_id
  role_definition_name             = "AcrPull"
  principal_id                     = azurerm_kubernetes_cluster.aks.kubelet_identity[0].object_id
  skip_service_principal_aad_check = true
}

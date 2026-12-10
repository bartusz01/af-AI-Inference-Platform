# GPU node pool. Disabled by default and plan-only on the free trial: the
# subscription has 4 regional vCPUs and 0 quota for modern GPU families, so
# this can never be applied here. See docs/gpu-node-pool.md.

locals {
  # vCPUs the GPU pool adds at its maximum size. Read by the precondition in aks.tf.
  gpu_vcpus = var.enable_gpu_pool ? var.gpu_max_count * var.gpu_vcpus : 0
}

resource "azurerm_kubernetes_cluster_node_pool" "gpu" {
  count = var.enable_gpu_pool ? 1 : 0

  name                  = "gpu"
  kubernetes_cluster_id = azurerm_kubernetes_cluster.aks.id
  mode                  = "User"
  vm_size               = var.gpu_vm_size
  auto_scaling_enabled  = true
  min_count             = 0
  max_count             = var.gpu_max_count
  os_disk_size_gb       = 64
  zones                 = local.zones
  vnet_subnet_id        = azurerm_subnet.nodes.id
  tags                  = local.tags

  # Spot is NOT used by default. To try it, add:
  #   priority        = "Spot"
  #   eviction_policy = "Delete"
  #   spot_max_price  = -1
  # Spot nodes are much cheaper but can be evicted at any time with ~30 s
  # notice, and may be unavailable when capacity is short. A model server
  # would lose its in-flight requests and need to reload the model weights.
  # Spot pools also get the taint
  # kubernetes.azure.com/scalesetpriority=spot:NoSchedule automatically.

  node_labels = {
    accelerator = "nvidia-t4"
  }
  node_taints = ["sku=gpu:NoSchedule"]

  lifecycle {
    precondition {
      condition     = var.allow_exceed_quota_check || local.total_vcpus + local.gpu_vcpus <= var.max_total_vcpus
      error_message = "The GPU pool cannot be created on this subscription (4 regional vCPUs, GPU family quota 0). Use var.allow_exceed_quota_check = true for `terraform plan` only, never for apply."
    }
  }
}

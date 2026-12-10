# Platform layer: created and destroyed every AKS session.
#
# Cost (UNVERIFIED, check the Azure pricing calculator): about 0.3 USD/hour in
# total: 2 x Standard_D2s_v5 at ~0.1 USD/h each, Standard LB + public IP at
# ~0.03 USD/h, small disks. AKS Free tier has no control-plane fee.
#
# vCPU cap: the free trial allows 4 regional vCPUs and both pools together use
# all 4. AKS upgrades (Kubernetes version or node image) need a surge node,
# which would exceed the cap, so upgrades are blocked. To change the version,
# destroy and re-apply the layer.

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
    layer   = "platform"
  }

  # Both pools use the same zone list. An empty list means "no zones" (null).
  zones = length(var.node_zones) == 0 ? null : var.node_zones

  total_vcpus = (
    var.single_pool_fallback
    ? var.fallback_vcpus
    : var.system_node_count * var.system_vcpus + var.infer_node_count * var.infer_vcpus
  )
}

resource "azurerm_resource_group" "platform" {
  name     = "rg-afinf-platform"
  location = var.location
  tags     = local.tags

  lifecycle {
    precondition {
      condition     = data.azurerm_subscription.current.subscription_id == var.subscription_id
      error_message = "The provider's subscription differs from var.subscription_id."
    }
  }
}

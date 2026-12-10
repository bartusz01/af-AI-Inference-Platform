# GPU node pool (plan-only)

`infra/terraform/platform/gpu_pool.tf` defines a GPU node pool. It is
disabled by default (`enable_gpu_pool = false`) and is **never applied** on
the owner's free trial. It shows the pattern and explains the quota and cost
limits.

## What the quota table showed

The owner's quota output of 2026-11-26 showed:

- Total Regional vCPUs = 4.
- Modern GPU families (T4, A10, A100, H100) = 0.
- Only retired NC/NV families = 6.

The platform layer already uses all 4 regional vCPUs (two `Standard_D2s_v5`
nodes). A `Standard_NC4as_T4_v3` node has 4 vCPUs, so it would exceed the
regional total, and the T4 family quota is 0 on top of that. Azure would
reject the node pool creation. The retired NC/NV families are not usable for a
current AKS setup.

## Using the pool in plan

- The default `terraform plan` is unchanged: the new resource has
  `count = var.enable_gpu_pool ? 1 : 0`, and the new `gpu_vcpus` local is 0.
- With `-var enable_gpu_pool=true` alone, the vCPU precondition fails with a
  clear message.
- To inspect the pool, run
  `terraform plan -var enable_gpu_pool=true -var allow_exceed_quota_check=true`.
  It shows one extra node pool. **Never run `apply` with these flags.**

Pool settings: label `accelerator=nvidia-t4`, taint `sku=gpu:NoSchedule`,
autoscaling min 0 and max 1, 64 GB OS disk, on-demand (not spot). Spot is
cheaper but nodes can be evicted at any time; see the comment in `gpu_pool.tf`.

## Steps for real AKS

1. Request quota in the Azure portal (Quotas > Compute, your region): the
   GPU family of the VM size (for T4, `Standard NCASv3_T4 Family`) and enough
   Total Regional vCPUs. This normally needs a pay-as-you-go subscription.
2. Set `enable_gpu_pool = true`, raise `max_total_vcpus`, and apply.
3. Install the NVIDIA device plugin (DaemonSet, tolerating `sku=gpu:NoSchedule`)
   or the NVIDIA GPU Operator.
4. Request GPUs in pods with `resources.limits: nvidia.com/gpu: 1`, plus
   `nodeSelector: accelerator: nvidia-t4` and a toleration for
   `sku=gpu:NoSchedule`.
5. Scaling from 0 means the first pod waits several minutes for a node.
   Destroy the pool when not in use: GPU nodes are expensive.

## Why the free trial cannot take it

Free trial subscriptions cannot get GPU quota or more than 4 regional vCPUs
without upgrading to pay-as-you-go. The owner will not upgrade, so the pool
stays plan-only.

## Difference from the kind simulation

The kind cluster only simulates scheduling: node labels and taints
(`accelerator`, `sku=gpu`) so nodeSelector and toleration manifests can be
tested. It has no GPU, driver, device plugin or `nvidia.com/gpu` resource, so a
pod requesting a GPU would stay Pending.

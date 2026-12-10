variable "subscription_id" {
  description = "Azure subscription ID to deploy into. Required; the plan fails if the active subscription differs."
  type        = string
}

variable "api_server_authorized_ip_ranges" {
  description = "CIDR ranges allowed to reach the public AKS API server (the owner's IP, e.g. [\"203.0.113.7/32\"]). Required, no default."
  type        = list(string)

  validation {
    condition     = length(var.api_server_authorized_ip_ranges) > 0 && !contains(var.api_server_authorized_ip_ranges, "0.0.0.0/0")
    error_message = "Provide at least one CIDR and do not use 0.0.0.0/0."
  }
}

variable "acr_id" {
  description = "Resource ID of the foundation ACR (output acr_id of the foundation layer). The kubelet identity gets AcrPull on it."
  type        = string
}

variable "location" {
  description = "Azure region for all platform resources."
  type        = string
  default     = "westeurope"
}

variable "kubernetes_version" {
  description = "Pinned AKS Kubernetes version (for example 1.33). The owner picks it with `az aks get-versions --location westeurope`. Automatic upgrades are off and manual upgrades are blocked by the vCPU cap, so the cluster stays on this version until destroyed."
  type        = string
}

variable "node_zones" {
  description = "Availability zones for all node pools. Default [\"1\"] because Standard_D2s_v5 is only available to this subscription in westeurope zone 1 (zones 2 and 3 are NotAvailableForSubscription). An empty list means no zones."
  type        = list(string)
  default     = ["1"]
}

variable "system_vm_size" {
  description = "VM size of the system pool."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "system_vcpus" {
  description = "vCPUs per node of system_vm_size. Used only by the 4-vCPU precondition; keep in sync with the VM size."
  type        = number
  default     = 2
}

variable "system_node_count" {
  description = "Number of system pool nodes (fixed, no autoscaling)."
  type        = number
  default     = 1
}

variable "infer_vm_size" {
  description = "VM size of the inference pool."
  type        = string
  default     = "Standard_D2s_v5"
}

variable "infer_vcpus" {
  description = "vCPUs per node of infer_vm_size. Used only by the 4-vCPU precondition; keep in sync with the VM size."
  type        = number
  default     = 2
}

variable "infer_node_count" {
  description = "Number of inference pool nodes (fixed, no autoscaling)."
  type        = number
  default     = 1
}

variable "single_pool_fallback" {
  description = "Fallback A3: one untainted 4-vCPU system pool (fallback_vm_size) and no separate inference pool."
  type        = bool
  default     = false
}

variable "fallback_vm_size" {
  description = "VM size of the single pool when single_pool_fallback is true."
  type        = string
  default     = "Standard_D4s_v5"
}

variable "fallback_vcpus" {
  description = "vCPUs of fallback_vm_size. Used only by the 4-vCPU precondition."
  type        = number
  default     = 4
}

variable "enable_gpu_pool" {
  description = "Create the GPU node pool (gpu_pool.tf). Keep false on the free trial: GPU quota is 0, so it can only be planned, never applied."
  type        = bool
  default     = false
}

variable "gpu_vm_size" {
  description = "VM size of the GPU pool."
  type        = string
  default     = "Standard_NC4as_T4_v3"
}

variable "gpu_vcpus" {
  description = "vCPUs per node of gpu_vm_size. Used only by the vCPU precondition; keep in sync with the VM size."
  type        = number
  default     = 4
}

variable "gpu_max_count" {
  description = "Maximum GPU nodes (autoscaler upper bound). The minimum is 0."
  type        = number
  default     = 1
}

variable "allow_exceed_quota_check" {
  description = "Skip the vCPU quota preconditions. Use only for `terraform plan` to inspect the GPU pool; never with apply."
  type        = bool
  default     = false
}

variable "max_total_vcpus" {
  description = "Regional vCPU quota of the free trial. Do not raise."
  type        = number
  default     = 4
}

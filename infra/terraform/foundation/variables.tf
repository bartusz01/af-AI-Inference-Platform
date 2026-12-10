variable "subscription_id" {
  description = "Azure subscription ID to deploy into. Required; the plan fails if the active subscription differs."
  type        = string
}

variable "location" {
  description = "Azure region for all foundation resources."
  type        = string
  default     = "westeurope"
}

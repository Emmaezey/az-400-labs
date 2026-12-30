variable "subscription_id" {
  type        = string
  description = "Azure subscription ID. Leave null and set ARM_SUBSCRIPTION_ID instead if you prefer."
  default     = null
}

variable "resource_group_name" {
  type    = string
  default = "rg-az400-p4"
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "acr_name" {
  type        = string
  description = "Globally unique ACR name, 5-50 lowercase letters and numbers."
  validation {
    condition     = can(regex("^[a-z0-9]{5,50}$", var.acr_name))
    error_message = "acr_name must be 5-50 lowercase letters and numbers."
  }
}

variable "acr_sku" {
  type    = string
  default = "Basic"
}

variable "deploy_aks" {
  type        = bool
  description = "Set true to also create a small AKS cluster for the stretch goal."
  default     = false
}

variable "aks_name" {
  type    = string
  default = "aks-az400-p4"
}

variable "node_vm_size" {
  type    = string
  default = "Standard_B2s"
}

variable "subscription_id" {
  type        = string
  description = "Azure subscription ID."
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "prefix" {
  type        = string
  default     = "az400p1"
  description = "Short prefix for resource names."
}

variable "ado_org_url" {
  type        = string
  description = "Azure DevOps organization URL, e.g. https://dev.azure.com/contoso"
}

variable "pool_name" {
  type    = string
  default = "Project1-MDP"
}

variable "image_version" {
  type        = string
  default     = "1.0.0"
  description = "Gallery image version published by Packer."
}

variable "image_alias" {
  type    = string
  default = "fabrikam-sdk"
}

variable "deploy_pool" {
  type        = bool
  default     = false
  description = "Stage 1 = false (gallery + dev center). Stage 2 = true after `packer build`."
}

variable "maximum_concurrency" {
  type    = number
  default = 1
}

variable "grace_period" {
  type        = string
  default     = "01:00:00"
  description = "How long an idle stateful agent waits for another job before it is deleted."
}

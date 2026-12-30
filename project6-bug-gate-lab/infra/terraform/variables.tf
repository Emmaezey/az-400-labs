variable "prefix" {
  type    = string
  default = "az400p6"
}

variable "resource_group_name" {
  type    = string
  default = "rg-az400-p6"
}

variable "location" {
  type    = string
  default = "eastus"
}

variable "sku_name" {
  type        = string
  default     = "F1"
  description = "F1 (free) or B1"
}

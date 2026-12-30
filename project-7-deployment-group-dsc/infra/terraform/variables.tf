variable "prefix" {
  type    = string
  default = "p7"
}

variable "location" {
  type    = string
  default = "eastus2"
}

variable "vm_count" {
  type    = number
  default = 2
}

variable "vm_size" {
  type    = string
  default = "Standard_B2s"
}

variable "admin_username" {
  type    = string
  default = "azureadmin"
}

variable "admin_password" {
  type      = string
  sensitive = true
}

variable "allowed_rdp_source" {
  description = "Your public IP in CIDR form, e.g. 203.0.113.10/32"
  type        = string
}

variable "azdo_org_url" {
  description = "https://dev.azure.com/yourorg"
  type        = string
}

variable "azdo_project" {
  type    = string
  default = "Project7"
}

variable "deployment_group_name" {
  type    = string
  default = "Group7"
}

variable "azdo_pat" {
  description = "PAT with Deployment Groups (Read & manage). Empty = skip agent registration."
  type        = string
  sensitive   = true
  default     = ""
}

variable "enable_machine_configuration" {
  description = "Install Azure Machine Configuration prerequisites (successor to Automation DSC)."
  type        = bool
  default     = true
}

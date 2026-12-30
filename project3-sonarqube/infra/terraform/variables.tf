variable "location" {
  description = "Azure region"
  type        = string
  default     = "eastus"
}

variable "resource_group_name" {
  description = "Resource group to create"
  type        = string
  default     = "rg-az400-project3-sonarqube"
}

variable "dns_label_prefix" {
  description = "Prefix for the public DNS label; a random suffix keeps it unique"
  type        = string
  default     = "sonar-az400"
}

variable "sonar_image" {
  description = "SonarQube image tag"
  type        = string
  default     = "sonarqube:community"
}

variable "tags" {
  type = map(string)
  default = {
    project = "az400-project3"
    purpose = "sonarqube-lab"
  }
}

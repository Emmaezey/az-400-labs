# Project 3 - SonarQube on Azure Container Instances, Terraform version of infra/bicep/main.bicep

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "random_password" "db" {
  length  = 24
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = var.resource_group_name
  location = var.location
  tags     = var.tags
}

locals {
  dns_label = "${var.dns_label_prefix}-${random_string.suffix.result}"
  db_user   = "sonar"
  db_name   = "sonarqube"
}

resource "azurerm_container_group" "sonar" {
  name                = "cg-sonarqube-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  os_type             = "Linux"
  ip_address_type     = "Public"
  dns_name_label      = local.dns_label
  restart_policy      = "OnFailure"
  tags                = var.tags

  container {
    name   = "postgres"
    image  = "postgres:16-alpine"
    cpu    = 1
    memory = 1

    environment_variables = {
      POSTGRES_USER = local.db_user
      POSTGRES_DB   = local.db_name
    }
    secure_environment_variables = {
      POSTGRES_PASSWORD = random_password.db.result
    }

    ports {
      port     = 5432
      protocol = "TCP"
    }
  }

  container {
    name   = "sonarqube"
    image  = var.sonar_image
    cpu    = 2
    memory = 4

    environment_variables = {
      SONAR_JDBC_URL                    = "jdbc:postgresql://localhost:5432/${local.db_name}"
      SONAR_JDBC_USERNAME               = local.db_user
      SONAR_ES_BOOTSTRAP_CHECKS_DISABLE = "true" # ACI cannot set vm.max_map_count (lab only)
    }
    secure_environment_variables = {
      SONAR_JDBC_PASSWORD = random_password.db.result
    }

    ports {
      port     = 9000
      protocol = "TCP"
    }

    liveness_probe {
      http_get {
        path   = "/api/system/status"
        port   = 9000
        scheme = "http"
      }
      initial_delay_seconds = 240
      period_seconds        = 30
      failure_threshold     = 10
    }
  }

  exposed_port {
    port     = 9000
    protocol = "TCP"
  }
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}"
  location = var.location
}

# ---------- Azure Compute Gallery (Packer publishes the agent image here) ----------
resource "azurerm_shared_image_gallery" "gallery" {
  name                = "gal${var.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  description         = "AZ-400 Project 1 build-agent images"
}

resource "azurerm_shared_image" "agent" {
  name                = "ubuntu2404-fabrikam-sdk"
  gallery_name        = azurerm_shared_image_gallery.gallery.name
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  os_type             = "Linux"
  hyper_v_generation  = "V2"
  specialized         = false # generalized: required by Managed DevOps Pools

  identifier {
    publisher = "Contoso"
    offer     = "az400-project1"
    sku       = "ubuntu2404-fabrikam-sdk"
  }
}

# Managed DevOps Pools reads the image through the "DevOpsInfrastructure" service principal.
data "azuread_service_principal" "devops_infrastructure" {
  display_name = "DevOpsInfrastructure"
}

resource "azurerm_role_assignment" "mdp_gallery_reader" {
  scope                = azurerm_shared_image_gallery.gallery.id
  role_definition_name = "Compute Gallery Image Reader"
  principal_id         = data.azuread_service_principal.devops_infrastructure.object_id
}

# ---------- Dev Center + project (required parent of a Managed DevOps Pool) ----------
resource "azurerm_dev_center" "dc" {
  name                = "dc-${var.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
}

resource "azurerm_dev_center_project" "dcp" {
  name                = "dcp-${var.prefix}"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  dev_center_id       = azurerm_dev_center.dc.id
}

# ---------- Managed DevOps Pool (stateful agents = incremental builds) ----------
resource "azapi_resource" "pool" {
  count     = var.deploy_pool ? 1 : 0
  type      = "Microsoft.DevOpsInfrastructure/pools@2025-09-20"
  name      = var.pool_name
  parent_id = azurerm_resource_group.rg.id
  location  = azurerm_resource_group.rg.location

  body = {
    properties = {
      devCenterProjectResourceId = azurerm_dev_center_project.dcp.id
      maximumConcurrency         = var.maximum_concurrency
      organizationProfile = {
        kind = "AzureDevOps"
        organizations = [{
          url         = var.ado_org_url
          parallelism = var.maximum_concurrency
        }]
        permissionProfile = { kind = "CreatorOnly" }
      }
      agentProfile = {
        kind                = "Stateful"
        maxAgentLifetime    = "7.00:00:00"
        gracePeriodTimeSpan = var.grace_period
      }
      fabricProfile = {
        kind = "Vmss"
        sku  = { name = "Standard_D2ads_v5" }
        images = [{
          resourceId = "${azurerm_shared_image.agent.id}/versions/${var.image_version}"
          aliases    = [var.image_alias]
          buffer     = "*"
        }]
        osProfile      = { logonType = "Service" }
        storageProfile = { osDiskStorageAccountType = "StandardSSD" }
      }
    }
  }

  depends_on = [azurerm_role_assignment.mdp_gallery_reader]
}

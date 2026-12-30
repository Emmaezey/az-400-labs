# =====================================================================
# Project 7 - Deployment group "Group7" + Azure Automation State Configuration
# Terraform version of ../bicep/main.bicep (same resources, same names).
# Run ../../scripts/create-pool-and-group.sh FIRST so Pool7/Group7 exist.
# =====================================================================

locals {
  dsc_config_name  = "WebServerConfig"
  node_config_name = "WebServerConfig.localhost"
  vms              = { for i in range(var.vm_count) : "vm${i + 1}" => i }
}

resource "random_string" "suffix" {
  length  = 6
  upper   = false
  special = false
}

resource "azurerm_resource_group" "rg" {
  name     = "rg-${var.prefix}-project7"
  location = var.location
}

# ---------------- Network ----------------
resource "azurerm_network_security_group" "nsg" {
  name                = "${var.prefix}-nsg"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  security_rule {
    name                       = "allow-rdp-from-me"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = var.allowed_rdp_source
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "3389"
  }

  security_rule {
    name                       = "allow-http"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_address_prefix      = "Internet"
    source_port_range          = "*"
    destination_address_prefix = "*"
    destination_port_range     = "80"
  }
}

resource "azurerm_virtual_network" "vnet" {
  name                = "${var.prefix}-vnet"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  address_space       = ["10.70.0.0/16"]
}

resource "azurerm_subnet" "group7" {
  name                 = "group7"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = ["10.70.1.0/24"]
}

resource "azurerm_subnet_network_security_group_association" "group7" {
  subnet_id                 = azurerm_subnet.group7.id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

resource "azurerm_public_ip" "pip" {
  for_each            = local.vms
  name                = "${var.prefix}-${each.key}-pip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  domain_name_label   = "${var.prefix}-${each.key}-${random_string.suffix.result}"
}

resource "azurerm_network_interface" "nic" {
  for_each            = local.vms
  name                = "${var.prefix}-${each.key}-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "ipconfig1"
    subnet_id                     = azurerm_subnet.group7.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.pip[each.key].id
  }
}

# ---------------- VMs (the Group7 computers) ----------------
resource "azurerm_windows_virtual_machine" "vm" {
  for_each            = local.vms
  name                = "${var.prefix}-${each.key}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  size                = var.vm_size
  admin_username      = var.admin_username
  admin_password      = var.admin_password

  network_interface_ids = [azurerm_network_interface.nic[each.key].id]

  os_disk {
    caching              = "ReadWrite"
    storage_account_type = "StandardSSD_LRS"
  }

  source_image_reference {
    publisher = "MicrosoftWindowsServer"
    offer     = "WindowsServer"
    sku       = "2022-datacenter-azure-edition"
    version   = "latest"
  }

  dynamic "identity" {
    for_each = var.enable_machine_configuration ? [1] : []
    content {
      type = "SystemAssigned"
    }
  }

  boot_diagnostics {}

  tags = {
    deploymentGroup = var.deployment_group_name
    project         = var.azdo_project
  }
}

# ---------------- Azure Automation + DSC ----------------
resource "azurerm_automation_account" "aa" {
  name                = "${var.prefix}-automation-${random_string.suffix.result}"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  sku_name            = "Basic"
}

resource "azurerm_automation_dsc_configuration" "web" {
  name                    = local.dsc_config_name
  resource_group_name     = azurerm_resource_group.rg.name
  automation_account_name = azurerm_automation_account.aa.name
  location                = azurerm_resource_group.rg.location
  content_embedded        = file("${path.module}/../../dsc/WebServerConfig.ps1")
}

# azurerm has no "compile" resource, so we call the ARM API directly with azapi.
# Changing the DSC file changes the name -> a new compilation job.
resource "azapi_resource" "compile" {
  type      = "Microsoft.Automation/automationAccounts/compilationjobs@2022-08-08"
  name      = "compile-${substr(sha1(azurerm_automation_dsc_configuration.web.content_embedded), 0, 12)}"
  parent_id = azurerm_automation_account.aa.id
  body = {
    properties = {
      configuration = { name = azurerm_automation_dsc_configuration.web.name }
    }
  }
}

# DSC extension: register each VM as a pull node (ApplyAndAutoCorrect)
resource "azurerm_virtual_machine_extension" "dsc" {
  for_each                   = local.vms
  name                       = "Microsoft.Powershell.DSC"
  virtual_machine_id         = azurerm_windows_virtual_machine.vm[each.key].id
  publisher                  = "Microsoft.Powershell"
  type                       = "DSC"
  type_handler_version       = "2.83"
  auto_upgrade_minor_version = true

  settings = jsonencode({
    configurationArguments = {
      RegistrationUrl                = azurerm_automation_account.aa.dsc_server_endpoint
      NodeConfigurationName          = local.node_config_name
      ConfigurationMode              = "ApplyAndAutoCorrect"
      ConfigurationModeFrequencyMins = 15
      RefreshFrequencyMins           = 30
      RebootNodeIfNeeded             = true
      ActionAfterReboot              = "ContinueConfiguration"
      AllowModuleOverwrite           = false
    }
  })

  protected_settings = jsonencode({
    configurationArguments = {
      RegistrationKey = {
        userName = "NOT_USED"
        Password = azurerm_automation_account.aa.dsc_primary_access_key
      }
    }
  })

  depends_on = [azapi_resource.compile]
}

# ---------------- Run Command: register the deployment group agent ----------------
resource "azurerm_virtual_machine_run_command" "register_agent" {
  for_each           = var.azdo_pat == "" ? {} : local.vms
  name               = "register-deployment-agent"
  location           = azurerm_resource_group.rg.location
  virtual_machine_id = azurerm_windows_virtual_machine.vm[each.key].id

  source {
    script = file("${path.module}/../../scripts/register-deployment-agent.ps1")
  }

  parameter {
    name  = "OrganizationUrl"
    value = var.azdo_org_url
  }
  parameter {
    name  = "ProjectName"
    value = var.azdo_project
  }
  parameter {
    name  = "DeploymentGroupName"
    value = var.deployment_group_name
  }
  parameter {
    name  = "Tags"
    value = "web,dsc,${each.key}"
  }
  protected_parameter {
    name  = "Pat"
    value = var.azdo_pat
  }

  depends_on = [azurerm_virtual_machine_extension.dsc]
}

# ---------------- Optional: Machine Configuration prerequisites ----------------
resource "azurerm_virtual_machine_extension" "guest_config" {
  for_each                   = var.enable_machine_configuration ? local.vms : {}
  name                       = "AzurePolicyforWindows"
  virtual_machine_id         = azurerm_windows_virtual_machine.vm[each.key].id
  publisher                  = "Microsoft.GuestConfiguration"
  type                       = "ConfigurationforWindows"
  type_handler_version       = "1.29"
  auto_upgrade_minor_version = true
  automatic_upgrade_enabled  = true

  depends_on = [azurerm_virtual_machine_run_command.register_agent]
}

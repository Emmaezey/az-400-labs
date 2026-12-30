// =====================================================================
// Project 7 - Deployment group "Group7" + Azure Automation State Configuration
//
// Creates:
//   * VNet / subnet / NSG
//   * N Windows Server 2022 VMs (the "computers in Group7")
//   * Azure Automation account with the DSC configuration "WebServerConfig",
//     uploaded and compiled
//   * DSC VM extension on every VM -> registers the VM as a DSC node that
//     pulls "WebServerConfig.localhost" in ApplyAndAutoCorrect mode
//   * VM Run Command on every VM -> installs the Azure Pipelines agent and
//     registers it in deployment group Group7 (backed by Pool7)
//   * (optional) Machine Configuration prerequisites (managed identity +
//     guest configuration extension) so you can try the successor service
//
// Run scripts/create-pool-and-group.sh FIRST so Pool7/Group7 exist.
// =====================================================================

targetScope = 'resourceGroup'

@description('Prefix for resource names.')
param prefix string = 'p7'

param location string = resourceGroup().location

@minValue(1)
@maxValue(4)
param vmCount int = 2

param vmSize string = 'Standard_B2s'

param adminUsername string = 'azureadmin'

@secure()
param adminPassword string

@description('Your public IP in CIDR form (e.g. 203.0.113.10/32) for RDP. Never use * here.')
param allowedRdpSource string

// ---- Azure DevOps (deployment group agent) ----
@description('https://dev.azure.com/yourorg')
param azdoOrgUrl string

param azdoProject string = 'Project7'

param deploymentGroupName string = 'Group7'

@secure()
@description('PAT with Deployment Groups (Read & manage). Leave empty to skip agent registration.')
param azdoPat string = ''

// ---- DSC ----
@description('Change to force a new compilation job (names must be unique).')
param compileJobName string = newGuid()

@description('Also install the Azure Machine Configuration prerequisites (the successor to Automation DSC).')
param enableMachineConfiguration bool = true

var dscConfigName = 'WebServerConfig'
var nodeConfigName = '${dscConfigName}.localhost'

// ---------------------------------------------------------------------
// Network
// ---------------------------------------------------------------------
resource nsg 'Microsoft.Network/networkSecurityGroups@2024-05-01' = {
  name: '${prefix}-nsg'
  location: location
  properties: {
    securityRules: [
      {
        name: 'allow-rdp-from-me'
        properties: {
          priority: 100
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: allowedRdpSource
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '3389'
        }
      }
      {
        name: 'allow-http'
        properties: {
          priority: 110
          direction: 'Inbound'
          access: 'Allow'
          protocol: 'Tcp'
          sourceAddressPrefix: 'Internet'
          sourcePortRange: '*'
          destinationAddressPrefix: '*'
          destinationPortRange: '80'
        }
      }
    ]
  }
}

resource vnet 'Microsoft.Network/virtualNetworks@2024-05-01' = {
  name: '${prefix}-vnet'
  location: location
  properties: {
    addressSpace: { addressPrefixes: [ '10.70.0.0/16' ] }
    subnets: [
      {
        name: 'group7'
        properties: {
          addressPrefix: '10.70.1.0/24'
          networkSecurityGroup: { id: nsg.id }
        }
      }
    ]
  }
}

// Standard public IPs give the VMs outbound internet (agent + DSC pull both
// connect OUTBOUND over 443) and let you browse the site on port 80.
resource pip 'Microsoft.Network/publicIPAddresses@2024-05-01' = [for i in range(0, vmCount): {
  name: '${prefix}-vm${i + 1}-pip'
  location: location
  sku: { name: 'Standard' }
  properties: {
    publicIPAllocationMethod: 'Static'
    dnsSettings: { domainNameLabel: toLower('${prefix}-vm${i + 1}-${uniqueString(resourceGroup().id)}') }
  }
}]

resource nic 'Microsoft.Network/networkInterfaces@2024-05-01' = [for i in range(0, vmCount): {
  name: '${prefix}-vm${i + 1}-nic'
  location: location
  properties: {
    ipConfigurations: [
      {
        name: 'ipconfig1'
        properties: {
          subnet: { id: vnet.properties.subnets[0].id }
          privateIPAllocationMethod: 'Dynamic'
          publicIPAddress: { id: pip[i].id }
        }
      }
    ]
  }
}]

// ---------------------------------------------------------------------
// Virtual machines (the Group7 computers)
// ---------------------------------------------------------------------
resource vm 'Microsoft.Compute/virtualMachines@2024-07-01' = [for i in range(0, vmCount): {
  name: '${prefix}-vm${i + 1}'
  location: location
  identity: enableMachineConfiguration ? { type: 'SystemAssigned' } : null
  tags: {
    deploymentGroup: deploymentGroupName
    project: azdoProject
  }
  properties: {
    hardwareProfile: { vmSize: vmSize }
    osProfile: {
      computerName: '${prefix}-vm${i + 1}'
      adminUsername: adminUsername
      adminPassword: adminPassword
      windowsConfiguration: {
        provisionVMAgent: true
        enableAutomaticUpdates: true
      }
    }
    storageProfile: {
      imageReference: {
        publisher: 'MicrosoftWindowsServer'
        offer: 'WindowsServer'
        sku: '2022-datacenter-azure-edition'
        version: 'latest'
      }
      osDisk: {
        createOption: 'FromImage'
        managedDisk: { storageAccountType: 'StandardSSD_LRS' }
        deleteOption: 'Delete'
      }
    }
    networkProfile: {
      networkInterfaces: [ { id: nic[i].id, properties: { deleteOption: 'Delete' } } ]
    }
    diagnosticsProfile: { bootDiagnostics: { enabled: true } }
  }
}]

// ---------------------------------------------------------------------
// Azure Automation account + DSC configuration + compilation
// ---------------------------------------------------------------------
resource automation 'Microsoft.Automation/automationAccounts@2023-11-01' = {
  name: '${prefix}-automation-${uniqueString(resourceGroup().id)}'
  location: location
  properties: {
    sku: { name: 'Basic' }
    publicNetworkAccess: true
  }
}

resource dscConfig 'Microsoft.Automation/automationAccounts/configurations@2022-08-08' = {
  parent: automation
  name: dscConfigName
  location: location
  properties: {
    description: 'Desired state for computers in deployment group Group7'
    logVerbose: false
    source: {
      type: 'embeddedContent'
      value: loadTextContent('../../dsc/WebServerConfig.ps1')
    }
  }
}

resource compile 'Microsoft.Automation/automationAccounts/compilationjobs@2022-08-08' = {
  parent: automation
  name: compileJobName
  properties: {
    configuration: { name: dscConfig.name }
  }
}

// ---------------------------------------------------------------------
// DSC extension: register each VM as a pull node of the Automation account
// ---------------------------------------------------------------------
resource dscExt 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for i in range(0, vmCount): {
  parent: vm[i]
  name: 'Microsoft.Powershell.DSC'
  location: location
  dependsOn: [ compile ]
  properties: {
    publisher: 'Microsoft.Powershell'
    type: 'DSC'
    typeHandlerVersion: '2.83'
    autoUpgradeMinorVersion: true
    settings: {
      configurationArguments: {
        RegistrationUrl: reference(automation.id, '2023-11-01').registrationUrl
        NodeConfigurationName: nodeConfigName
        ConfigurationMode: 'ApplyAndAutoCorrect'   // ApplyOnly | ApplyAndMonitor | ApplyAndAutoCorrect
        ConfigurationModeFrequencyMins: 15
        RefreshFrequencyMins: 30
        RebootNodeIfNeeded: true
        ActionAfterReboot: 'ContinueConfiguration'
        AllowModuleOverwrite: false
      }
    }
    protectedSettings: {
      configurationArguments: {
        RegistrationKey: {
          userName: 'NOT_USED'
          Password: listKeys(automation.id, '2023-11-01').keys[0].Value
        }
      }
    }
  }
}]

// ---------------------------------------------------------------------
// Run Command: install the Azure Pipelines agent into Group7
// ---------------------------------------------------------------------
resource registerAgent 'Microsoft.Compute/virtualMachines/runCommands@2024-07-01' = [for i in range(0, vmCount): if (!empty(azdoPat)) {
  parent: vm[i]
  name: 'register-deployment-agent'
  location: location
  dependsOn: [ dscExt[i] ]   // let DSC install IIS first
  properties: {
    asyncExecution: false
    timeoutInSeconds: 1800
    source: {
      script: loadTextContent('../../scripts/register-deployment-agent.ps1')
    }
    parameters: [
      { name: 'OrganizationUrl', value: azdoOrgUrl }
      { name: 'ProjectName', value: azdoProject }
      { name: 'DeploymentGroupName', value: deploymentGroupName }
      { name: 'Tags', value: 'web,dsc,vm${i + 1}' }
    ]
    protectedParameters: [
      { name: 'Pat', value: azdoPat }
    ]
  }
}]

// ---------------------------------------------------------------------
// Optional: Azure Machine Configuration prerequisites (successor service)
// ---------------------------------------------------------------------
resource guestConfigExt 'Microsoft.Compute/virtualMachines/extensions@2024-07-01' = [for i in range(0, vmCount): if (enableMachineConfiguration) {
  parent: vm[i]
  name: 'AzurePolicyforWindows'
  location: location
  dependsOn: [ registerAgent[i] ]  // extensions on one VM install one at a time
  properties: {
    publisher: 'Microsoft.GuestConfiguration'
    type: 'ConfigurationforWindows'
    typeHandlerVersion: '1.29'
    autoUpgradeMinorVersion: true
    enableAutomaticUpgrade: true
    settings: {}
    protectedSettings: {}
  }
}]

output automationAccountName string = automation.name
output dscNodeConfiguration string = nodeConfigName
output vmNames array = [for i in range(0, vmCount): vm[i].name]
output siteUrls array = [for i in range(0, vmCount): 'http://${pip[i].properties.dnsSettings.fqdn}/app/']

// Project 4 infrastructure: Azure Container Registry, plus an optional AKS cluster
// that can pull from it. Deploy at resource-group scope:
//   az deployment group create -g rg-az400-p4 -f main.bicep -p acrName=<unique> deployAks=true

@description('Globally unique ACR name, 5-50 lowercase letters and numbers.')
@minLength(5)
@maxLength(50)
param acrName string

param location string = resourceGroup().location

@allowed(['Basic', 'Standard', 'Premium'])
param acrSku string = 'Basic'

@description('Set true to also create a small AKS cluster for the stretch goal.')
param deployAks bool = false

param aksName string = 'aks-az400-p4'
param nodeCount int = 1
param nodeVmSize string = 'Standard_B2s'

resource acr 'Microsoft.ContainerRegistry/registries@2023-07-01' = {
  name: acrName
  location: location
  sku: { name: acrSku }
  properties: {
    // Keep the admin user off. Pipelines authenticate with a service principal or
    // workload identity instead, which is the practice the exam expects.
    adminUserEnabled: false
  }
}

resource aks 'Microsoft.ContainerService/managedClusters@2024-02-01' = if (deployAks) {
  name: aksName
  location: location
  identity: { type: 'SystemAssigned' }
  properties: {
    dnsPrefix: aksName
    agentPoolProfiles: [
      {
        name: 'system'
        mode: 'System'
        count: nodeCount
        vmSize: nodeVmSize
        osType: 'Linux'
      }
    ]
  }
}

// Built-in AcrPull role, so the AKS kubelet identity can pull images from ACR.
var acrPullRoleId = subscriptionResourceId('Microsoft.Authorization/roleDefinitions', '7f951dda-4ed3-4680-a7ca-43fe172d538d')

resource aksAcrPull 'Microsoft.Authorization/roleAssignments@2022-04-01' = if (deployAks) {
  name: guid(acr.id, aksName, 'AcrPull')
  scope: acr
  properties: {
    roleDefinitionId: acrPullRoleId
    principalId: deployAks ? aks!.properties.identityProfile.kubeletidentity.objectId : ''
    principalType: 'ServicePrincipal'
  }
}

output acrLoginServer string = acr.properties.loginServer
output acrId string = acr.id
output aksName string = deployAks ? aksName : ''

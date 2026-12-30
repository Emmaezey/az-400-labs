// Project 1 build-agent infrastructure (resource-group scope)
//   Stage 1 (deployPool = false): Azure Compute Gallery + image definition, Dev Center + project
//   Stage 2 (deployPool = true) : Managed DevOps Pool that runs STATEFUL agents from your Packer image
targetScope = 'resourceGroup'

@description('Azure region for every resource.')
param location string = resourceGroup().location

@description('Short prefix used in resource names, e.g. az400p1.')
@maxLength(12)
param prefix string = 'az400p1'

@description('Azure DevOps organization URL, e.g. https://dev.azure.com/contoso')
param adoOrgUrl string = ''

@description('Name of the agent pool that appears in Azure DevOps (unique in the org).')
@minLength(3)
@maxLength(44)
param poolName string = 'Project1-MDP'

@description('Image version published by Packer, e.g. 1.0.0.')
param imageVersion string = '1.0.0'

@description('Alias your pipeline demands with "ImageOverride -equals <alias>".')
param imageAlias string = 'fabrikam-sdk'

@description('Set to true only after Packer has published the image version.')
param deployPool bool = false

@description('Maximum agents running at once (keep at 1 for the lab: it maximises agent reuse).')
@minValue(1)
param maximumConcurrency int = 1

@description('How long an idle stateful agent waits for the next job before it is deleted.')
param gracePeriod string = '01:00:00'

var galleryName = replace('gal${prefix}', '-', '')
var imageDefinitionName = 'ubuntu2404-fabrikam-sdk'

// ---------- Azure Compute Gallery (where Packer publishes the agent image) ----------
resource gallery 'Microsoft.Compute/galleries@2024-03-03' = {
  name: galleryName
  location: location
  properties: {
    description: 'AZ-400 Project 1 build-agent images'
  }
}

resource imageDefinition 'Microsoft.Compute/galleries/images@2024-03-03' = {
  parent: gallery
  name: imageDefinitionName
  location: location
  properties: {
    osType: 'Linux'
    osState: 'Generalized'          // Managed DevOps Pools only supports generalized images
    hyperVGeneration: 'V2'
    identifier: {
      publisher: 'Contoso'
      offer: 'az400-project1'
      sku: imageDefinitionName
    }
  }
}

// ---------- Dev Center + project (Managed DevOps Pools requires a Dev Center project) ----------
resource devCenter 'Microsoft.DevCenter/devcenters@2025-02-01' = {
  name: 'dc-${prefix}'
  location: location
}

resource devCenterProject 'Microsoft.DevCenter/projects@2025-02-01' = {
  name: 'dcp-${prefix}'
  location: location
  properties: {
    devCenterId: devCenter.id
  }
}

// ---------- Managed DevOps Pool ----------
resource pool 'Microsoft.DevOpsInfrastructure/pools@2025-09-20' = if (deployPool) {
  name: poolName
  location: location
  properties: {
    devCenterProjectResourceId: devCenterProject.id
    maximumConcurrency: maximumConcurrency
    organizationProfile: {
      kind: 'AzureDevOps'
      organizations: [
        {
          url: adoOrgUrl
          parallelism: maximumConcurrency
        }
      ]
      permissionProfile: {
        kind: 'CreatorOnly'
      }
    }
    // STATEFUL = the same agent (and its _work folder) is reused by later jobs.
    // That is what makes incremental builds possible. Stateless = fresh VM every job.
    agentProfile: {
      kind: 'Stateful'
      maxAgentLifetime: '7.00:00:00'
      gracePeriodTimeSpan: gracePeriod
    }
    fabricProfile: {
      kind: 'Vmss'
      sku: {
        name: 'Standard_D2ads_v5'
      }
      images: [
        {
          resourceId: '${imageDefinition.id}/versions/${imageVersion}'
          aliases: [
            imageAlias
          ]
          buffer: '*'
        }
      ]
      osProfile: {
        logonType: 'Service'
      }
      storageProfile: {
        osDiskStorageAccountType: 'StandardSSD'
      }
    }
  }
}

output galleryName string = gallery.name
output imageDefinitionName string = imageDefinition.name
output imageDefinitionId string = imageDefinition.id
output poolName string = deployPool ? pool.name : 'not deployed yet'

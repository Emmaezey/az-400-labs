// Project 6 target: one Linux App Service plan + one Node.js web app.
// Deploy: az deployment group create -g rg-az400-p6 -f main.bicep -p main.bicepparam
@description('Short prefix used in resource names')
param prefix string = 'az400p6'

@description('Azure region')
param location string = resourceGroup().location

@description('App Service plan SKU. F1 is free; use B1 if F1 quota is used up in your region.')
@allowed([ 'F1', 'B1' ])
param skuName string = 'F1'

var suffix = uniqueString(resourceGroup().id)
var planName = '${prefix}-plan-${suffix}'
var appName = '${prefix}-app-${suffix}'

resource plan 'Microsoft.Web/serverfarms@2023-12-01' = {
  name: planName
  location: location
  kind: 'linux'
  sku: { name: skuName }
  properties: { reserved: true } // required for Linux
}

resource app 'Microsoft.Web/sites@2023-12-01' = {
  name: appName
  location: location
  properties: {
    serverFarmId: plan.id
    httpsOnly: true
    siteConfig: {
      linuxFxVersion: 'NODE|20-lts'
      appCommandLine: 'node src/server.js'
      minTlsVersion: '1.2'
      ftpsState: 'Disabled'
      alwaysOn: skuName != 'F1' // Always On is not available on Free
    }
  }
}

output webAppName string = app.name
output webAppUrl string = 'https://${app.properties.defaultHostName}'

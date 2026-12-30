using './main.bicep'

param prefix = 'p7'
param vmCount = 2
param vmSize = 'Standard_B2s'
param adminUsername = 'azureadmin'
param adminPassword = readEnvironmentVariable('P7_ADMIN_PASSWORD')
param allowedRdpSource = readEnvironmentVariable('P7_MY_IP_CIDR')   // e.g. 203.0.113.10/32

param azdoOrgUrl = readEnvironmentVariable('AZDO_ORG_URL')          // https://dev.azure.com/yourorg
param azdoProject = 'Project7'
param deploymentGroupName = 'Group7'
param azdoPat = readEnvironmentVariable('AZDO_PAT', '')

param enableMachineConfiguration = true

using './main.bicep'

param prefix = 'az400p1'
param adoOrgUrl = 'https://dev.azure.com/<your-org>'
param poolName = 'Project1-MDP'
param imageVersion = '1.0.0'
param imageAlias = 'fabrikam-sdk'
// Stage 1: false. Stage 2 (after `packer build`): true.
param deployPool = false

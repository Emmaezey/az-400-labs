// assignment.bicep - assign the Machine Configuration package DIRECTLY to the
// Group7 VMs (no Azure Policy). Good for a lab; use the Policy path in
// build-and-assign.ps1 when you want every new VM covered automatically.
//
//   az deployment group create -g rg-p7-project7 -f machine-configuration/assignment.bicep \
//     -p contentUri='<SAS URL>' contentHash='<SHA256 from build-and-assign.ps1>'

param vmNames array = [ 'p7-vm1', 'p7-vm2' ]

@secure()
param contentUri string

param contentHash string

param configurationName string = 'WebServerMC'
param configurationVersion string = '1.0.0'

resource vms 'Microsoft.Compute/virtualMachines@2024-07-01' existing = [for name in vmNames: {
  name: name
}]

resource assignments 'Microsoft.GuestConfiguration/guestConfigurationAssignments@2024-04-05' = [for (name, i) in vmNames: {
  name: configurationName
  scope: vms[i]
  location: resourceGroup().location
  properties: {
    guestConfiguration: {
      name: configurationName
      version: configurationVersion
      contentUri: contentUri
      contentHash: contentHash
      assignmentType: 'ApplyAndAutoCorrect'
    }
  }
}]

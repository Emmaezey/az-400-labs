<#
  build-and-assign.ps1  (run in PowerShell 7 on your workstation or in a pipeline)

  1. Compiles WebServerMC.ps1 to a MOF
  2. Packages it with the GuestConfiguration module (AuditAndSet = enforce)
  3. Uploads the package to a storage account (private blob + SAS)
  4. Creates an Azure Policy definition (DeployIfNotExists, ApplyAndAutoCorrect)
     and assigns it to the lab resource group

  Prereqs: Az.Accounts, Az.Resources, Az.Storage, GuestConfiguration, PSDscResources
    Install-Module Az, GuestConfiguration, PSDscResources -Scope CurrentUser
    Install-Module PSDesiredStateConfiguration -RequiredVersion 2.0.7 -Scope CurrentUser
  Run it on Windows (PowerShell 7) so the Windows resources compile.
  The VMs need a system-assigned identity + the AzurePolicyforWindows extension
  (main.bicep / main.tf install both when enableMachineConfiguration = true).
#>
param(
    [Parameter(Mandatory)] [string] $ResourceGroupName,
    [Parameter(Mandatory)] [string] $StorageAccountName,   # globally unique, 3-24 lowercase
    [string] $Location = 'eastus2'
)
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot

# 1. Compile
. ./WebServerMC.ps1
WebServerMC -OutputPath ./out | Out-Null

# 2. Package (rename localhost.mof to the configuration name, as the docs recommend)
Rename-Item ./out/localhost.mof WebServerMC.mof -Force
$pkg = New-GuestConfigurationPackage -Name 'WebServerMC' `
        -Configuration './out/WebServerMC.mof' -Type AuditAndSet -Force

# 3. Upload
$sa = Get-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $StorageAccountName -ErrorAction SilentlyContinue
if (-not $sa) {
    $sa = New-AzStorageAccount -ResourceGroupName $ResourceGroupName -Name $StorageAccountName `
            -Location $Location -SkuName Standard_LRS -AllowBlobPublicAccess $false -MinimumTlsVersion TLS1_2
}
$ctx = $sa.Context
New-AzStorageContainer -Name 'machine-configuration' -Context $ctx -ErrorAction SilentlyContinue | Out-Null
Set-AzStorageBlobContent -Container 'machine-configuration' -File $pkg.Path -Blob 'WebServerMC.zip' -Context $ctx -Force | Out-Null
$contentUri = New-AzStorageBlobSASToken -Container 'machine-configuration' -Blob 'WebServerMC.zip' `
                -Permission r -ExpiryTime (Get-Date).AddYears(1) -Context $ctx -FullUri

$contentHash = (Get-FileHash -Path $pkg.Path -Algorithm SHA256).Hash
Write-Host "contentUri  = (SAS URL, kept secret)"
Write-Host "contentHash = $contentHash   <- use with assignment.bicep if you skip Policy"

# 4. Policy definition + assignment (the at-scale, 'minimize admin effort' path)
$policy = New-GuestConfigurationPolicy -PolicyId (New-Guid) `
    -ContentUri $contentUri `
    -DisplayName 'Project7 - Group7 web servers (Machine Configuration)' `
    -Description 'Keeps Group7 VMs in desired state. Successor to Azure Automation State Configuration.' `
    -Path './policy' -Platform 'Windows' -PolicyVersion '1.0.0' -Mode 'ApplyAndAutoCorrect' `
    -Tag @{ deploymentGroup = 'Group7' }

$def = New-AzPolicyDefinition -Name 'project7-group7-webserver-mc' -Policy $policy.Path
$rg  = Get-AzResourceGroup -Name $ResourceGroupName
$assignment = New-AzPolicyAssignment -Name 'project7-group7-mc' -Scope $rg.ResourceId -PolicyDefinition $def `
    -IdentityType SystemAssigned -Location $Location

# DeployIfNotExists needs its identity to hold "Guest Configuration Resource Contributor"
Start-Sleep -Seconds 20   # let the identity replicate
New-AzRoleAssignment -ObjectId $assignment.IdentityPrincipalId `
    -RoleDefinitionName 'Guest Configuration Resource Contributor' -Scope $rg.ResourceId | Out-Null

# Remediate the VMs that already exist
Start-AzPolicyRemediation -Name 'p7-mc-remediate' -PolicyAssignmentId $assignment.Id `
    -ResourceGroupName $ResourceGroupName | Out-Null

Write-Host "Assigned and remediation started. Watch: Portal > Machine Configuration (or Policy > Compliance)."

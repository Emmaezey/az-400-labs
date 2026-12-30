<#
  register-deployment-agent.ps1

  Runs ON each Windows VM (Bicep/Terraform push it with a VM Run Command,
  or you can paste it into an RDP session). It downloads the Azure Pipelines
  agent and registers it as a DEPLOYMENT GROUP target in Group7, which is
  backed by the org-level deployment pool Pool7.

  The PAT needs scope: Deployment Groups (Read & manage).
  Use a short-lived PAT and revoke it when the lab is done.
#>
param(
    [Parameter(Mandatory)] [string] $OrganizationUrl,          # https://dev.azure.com/yourorg
    [Parameter(Mandatory)] [string] $ProjectName,              # Project7
    [Parameter(Mandatory)] [string] $DeploymentGroupName,      # Group7
    [Parameter(Mandatory)] [string] $Pat,
    [string] $Tags = 'web,dsc,windows'
)

$ErrorActionPreference = 'Stop'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

$OrganizationUrl = $OrganizationUrl.TrimEnd('/')
$agentRoot = 'C:\azagent'

# Already configured? Then do nothing (makes re-runs of the Run Command safe).
if (Test-Path (Join-Path $agentRoot '.agent')) {
    Write-Output "Agent already configured in $agentRoot. Skipping."
    exit 0
}

New-Item -ItemType Directory -Force -Path $agentRoot | Out-Null
Set-Location $agentRoot

# Ask the organization which agent package to use (avoids hard-coding a version/CDN URL)
$auth    = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes(":$Pat"))
$headers = @{ Authorization = "Basic $auth" }
$pkgUri  = "$OrganizationUrl/_apis/distributedtask/packages/agent?platform=win-x64&`$top=1&api-version=7.1"
$pkg     = (Invoke-RestMethod -Uri $pkgUri -Headers $headers).value[0]
Write-Output "Downloading agent $($pkg.version.major).$($pkg.version.minor).$($pkg.version.patch)"

$zip = Join-Path $env:TEMP 'agent.zip'
Invoke-WebRequest -Uri $pkg.downloadUrl -OutFile $zip -UseBasicParsing
Expand-Archive -Path $zip -DestinationPath $agentRoot -Force
Remove-Item $zip -Force

# --deploymentgroup is the switch that makes this a deployment-group target
# (not a build/release pool agent).
& .\config.cmd --unattended `
    --deploymentgroup `
    --deploymentgroupname $DeploymentGroupName `
    --addDeploymentGroupTags --deploymentGroupTags $Tags `
    --agent $env:COMPUTERNAME `
    --url $OrganizationUrl `
    --projectname $ProjectName `
    --auth PAT --token $Pat `
    --work '_work' `
    --runAsService `
    --windowsLogonAccount 'NT AUTHORITY\SYSTEM' `
    --replace

if ($LASTEXITCODE -ne 0) { throw "config.cmd failed with exit code $LASTEXITCODE" }
Write-Output "Registered $env:COMPUTERNAME in deployment group '$DeploymentGroupName' with tags '$Tags'."

<#
  deploy.ps1 - runs ON each Group7 target, inside the deployment group job.
  Copies the site into the folder that DSC guarantees exists, and stamps
  server name + build number so you can see which VM served the page.
#>
param(
    [string] $Source = "$PSScriptRoot\site",
    [string] $Target = 'C:\inetpub\wwwroot\app',
    [string] $Build  = $env:BUILD_BUILDNUMBER
)
$ErrorActionPreference = 'Stop'

if (-not (Test-Path $Target)) {
    throw "$Target is missing. DSC should have created it - check node compliance in the Automation account."
}

Copy-Item -Path "$Source\*" -Destination $Target -Recurse -Force
$index = Join-Path $Target 'index.html'
(Get-Content $index -Raw).Replace('__SERVER__', $env:COMPUTERNAME).Replace('__BUILD__', "$Build") |
    Set-Content $index -Encoding UTF8

# Smoke test from the box itself
$r = Invoke-WebRequest -Uri 'http://localhost/app/' -UseBasicParsing
if ($r.StatusCode -ne 200) { throw "Smoke test failed: HTTP $($r.StatusCode)" }
Write-Output "Deployed build $Build to $env:COMPUTERNAME and smoke test passed."

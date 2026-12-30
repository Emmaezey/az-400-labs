<#
  WebServerMC.ps1  (Azure Machine Configuration / DSC v2 on PowerShell 7)

  The SAME desired state as ../dsc/WebServerConfig.ps1, written for the
  successor service. Differences to notice for the exam / real life:
    * Runs on PowerShell 7 with PSDesiredStateConfiguration 2.0.x
    * Uses PSDscResources (not the in-box PSDesiredStateConfiguration resources)
    * Delivered as a .zip package and assigned through Azure Policy or a
      guestConfigurationAssignment, NOT pulled from an Automation account
#>
Configuration WebServerMC
{
    Import-DscResource -ModuleName 'PSDscResources'

    Node 'localhost'
    {
        WindowsFeature IIS
        {
            Ensure = 'Present'
            Name   = 'Web-Server'
        }

        WindowsFeature AspNet45
        {
            Ensure    = 'Present'
            Name      = 'Web-Asp-Net45'
            DependsOn = '[WindowsFeature]IIS'
        }

        Service W3SVC
        {
            Name        = 'W3SVC'
            State       = 'Running'
            StartupType = 'Automatic'
            DependsOn   = '[WindowsFeature]IIS'
        }

        Registry Group7Tag
        {
            Ensure    = 'Present'
            Key       = 'HKEY_LOCAL_MACHINE\SOFTWARE\Contoso\Project7'
            ValueName = 'DeploymentGroup'
            ValueData = 'Group7'
            ValueType = 'String'
        }
    }
}

<#
  WebServerConfig.ps1  (Azure Automation State Configuration / DSC v1)

  The desired state for every machine in deployment group "Group7".
  Uploaded to the Automation account and compiled to the node configuration
  "WebServerConfig.localhost". Each VM's LCM pulls it and runs in
  ApplyAndAutoCorrect mode, so if someone removes IIS or stops W3SVC,
  DSC puts it back within ConfigurationModeFrequencyMins.

  Uses only the built-in PSDesiredStateConfiguration resources, so you
  don't have to import any modules into the Automation account.
#>
Configuration WebServerConfig
{
    Import-DscResource -ModuleName 'PSDesiredStateConfiguration'

    Node 'localhost'
    {
        # IIS role plus the bits the release pipeline needs
        WindowsFeature IIS
        {
            Ensure = 'Present'
            Name   = 'Web-Server'
        }

        WindowsFeature IISMgmtTools
        {
            Ensure    = 'Present'
            Name      = 'Web-Mgmt-Tools'
            DependsOn = '[WindowsFeature]IIS'
        }

        WindowsFeature AspNet45
        {
            Ensure    = 'Present'
            Name      = 'Web-Asp-Net45'
            DependsOn = '[WindowsFeature]IIS'
        }

        # The web server must always be running
        Service W3SVC
        {
            Name        = 'W3SVC'
            State       = 'Running'
            StartupType = 'Automatic'
            DependsOn   = '[WindowsFeature]IIS'
        }

        # Folder that the release pipeline deploys into
        File DeployFolder
        {
            Ensure          = 'Present'
            Type            = 'Directory'
            DestinationPath = 'C:\inetpub\wwwroot\app'
            DependsOn       = '[WindowsFeature]IIS'
        }

        # A marker file so you can SEE drift correction in the lab:
        # delete it on a VM and watch DSC recreate it.
        File DscMarker
        {
            Ensure          = 'Present'
            Type            = 'File'
            DestinationPath = 'C:\inetpub\wwwroot\dsc.txt'
            Contents        = 'This server is managed by Azure Automation State Configuration (Project7 / Group7).'
            DependsOn       = '[File]DeployFolder'
        }

        # Security baseline example: SMBv1 must stay off
        WindowsFeature NoSMB1
        {
            Ensure = 'Absent'
            Name   = 'FS-SMB1'
        }

        # Tag the box so you can tell it is a Group7 target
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

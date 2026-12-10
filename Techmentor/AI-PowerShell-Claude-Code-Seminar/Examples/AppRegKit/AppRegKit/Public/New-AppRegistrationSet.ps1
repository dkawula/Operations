function New-AppRegistrationSet {
    <#
    .SYNOPSIS
    Creates every app in a config file, plus each app's Azure role on the lab resource group. No portal.
    .DESCRIPTION
    The M3 "no-UI foundations" step. One config file describes the apps the course builds on:
    who signs in through them, which Graph permissions they hold, whether they use a certificate,
    and which Azure role they get on the lab resource group. Run it with -WhatIf first: it shows
    every app, permission and role assignment it would create, and changes nothing.
    .EXAMPLE
    New-AppRegistrationSet -ConfigPath .\config\seminar-apps.psd1 -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][ValidateScript({ Test-Path $_ -PathType Leaf })][string]$ConfigPath,
        [string]$OutputPath = (Join-Path (Get-Location) 'out')
    )
    $cfg = Import-PowerShellDataFile -Path $ConfigPath
    foreach ($app in $cfg.Apps) {
        $perms = @(@($app.DelegatedPermissions) + @($app.ApplicationPermissions) | Where-Object { $_ })
        Write-Information ("{0}: {1}" -f $app.DisplayName, ($(if ($perms) { $perms -join ', ' } else { 'no Graph permissions' }))) -InformationAction Continue
        $roles = @($app.AzureRoles | Where-Object { $_ })
        $copy = @{} + $app
        $copy.Remove('AzureRoles'); $copy.Remove('Purpose')
        $result = New-AppRegistrationFromConfig -App $copy -OutputPath $OutputPath
        foreach ($r in $roles) {
            $client = if ($result) { $result.ClientId } else { "<client ID of $($app.DisplayName)>" }
            Grant-AppAzureRole -ClientId $client -ResourceGroup $r.ResourceGroup -Role $r.Role | Out-Null
        }
        if ($result) { $result }
    }
}

function Connect-IntuneKit {
    <#
    .SYNOPSIS
        Signs in to Microsoft Graph with only the scopes the task needs, then shows who and which tenant.
    .DESCRIPTION
        Replaces Get-AuthToken (AzureAD module + ADAL + a global token variable). ADAL and the AzureAD
        module are retired. Delegated sign-in by default; pass -ClientId, -TenantId and
        -CertificateThumbprint for unattended (app-only) runs.
    .EXAMPLE
        Connect-IntuneKit                      # read-only, interactive
    .EXAMPLE
        Connect-IntuneKit -Mode Act            # adds PrivilegedOperations for sync/lock/retire/wipe
    .EXAMPLE
        Connect-IntuneKit -ClientId $adminScriptsApp -TenantId $tid     # delegated, through YOUR Lab 4 app
    .EXAMPLE
        Connect-IntuneKit -ClientId $app -TenantId $tid -CertificateThumbprint $thumb
    #>
    [CmdletBinding(DefaultParameterSetName = 'Delegated')]
    param(
        [ValidateSet('Read', 'Act')]
        [string]$Mode = 'Read',

        [Parameter(Mandatory, ParameterSetName = 'AppOnly')]
        [Parameter(Mandatory, ParameterSetName = 'DelegatedApp')] [string]$ClientId,
        [Parameter(Mandatory, ParameterSetName = 'AppOnly')]
        [Parameter(Mandatory, ParameterSetName = 'DelegatedApp')] [string]$TenantId,
        [Parameter(Mandatory, ParameterSetName = 'AppOnly')] [string]$CertificateThumbprint
    )
    if (-not (Get-Command -Name Connect-MgGraph -ErrorAction SilentlyContinue)) {
        throw 'Microsoft.Graph.Authentication is not installed. Run: Install-Module Microsoft.Graph.Authentication, Microsoft.Graph.DeviceManagement, Microsoft.Graph.DeviceManagement.Actions, Microsoft.Graph.Users -Scope CurrentUser'
    }
    if ($PSCmdlet.ParameterSetName -eq 'AppOnly') {
        Connect-MgGraph -ClientId $ClientId -TenantId $TenantId -CertificateThumbprint $CertificateThumbprint -NoWelcome -ErrorAction Stop
    }
    elseif ($PSCmdlet.ParameterSetName -eq 'DelegatedApp') {
        # Your own app registration from Lab 4 ('Seminar - Admin Scripts'), not the shared Graph PowerShell app.
        Connect-MgGraph -ClientId $ClientId -TenantId $TenantId -Scopes (Get-IntuneScope -Mode $Mode) -NoWelcome -ErrorAction Stop
    }
    else {
        Connect-MgGraph -Scopes (Get-IntuneScope -Mode $Mode) -NoWelcome -ErrorAction Stop
    }
    $ctx = Get-MgContext
    Write-Information "Connected to tenant $($ctx.TenantId) as $($ctx.Account) ($($ctx.AuthType)). Scopes: $($ctx.Scopes -join ', ')" -InformationAction Continue
    $ctx
}

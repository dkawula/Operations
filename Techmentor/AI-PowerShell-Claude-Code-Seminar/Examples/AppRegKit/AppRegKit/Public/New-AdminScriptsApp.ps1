function New-AdminScriptsApp {
    <#
    .SYNOPSIS
    Creates a dedicated public-client app that your admin scripts sign in through.
    .DESCRIPTION
    The front half of recipe 3. Instead of every script signing in through the shared
    "Microsoft Graph Command Line Tools" app, your team's scripts use their OWN app:
    Connect-MgGraph -ClientId <this app> -TenantId <tenant>. Then:
      - every run is a named, interactive sign-in by a real person (no secrets),
      - a Conditional Access policy can target this app and require MFA,
      - the Entra sign-in logs can be filtered to exactly this app (Get-AppSignInReport).
    .EXAMPLE
    New-AdminScriptsApp -DisplayName 'Admin Scripts - Lab' -DelegatedPermissions User.Read, Application.ReadWrite.All
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [string]$DisplayName = 'Admin Scripts',
        [string[]]$DelegatedPermissions = @('User.Read'),
        [string]$OutputPath = (Join-Path (Get-Location) 'out')
    )

    $app = @{
        DisplayName              = $DisplayName
        SignInAudience           = 'AzureADMyOrg'
        PublicClientRedirectUris = @('http://localhost')
        AllowDeviceCode          = $true
        DelegatedPermissions     = $DelegatedPermissions
    }
    $result = New-AppRegistrationFromConfig -App $app -OutputPath $OutputPath
    if ($result) {
        Write-Host "Next: sign your scripts in with  Connect-MgGraph -ClientId $($result.ClientId) -TenantId $($result.TenantId)" -ForegroundColor Cyan
        Write-Host "Then: create a Conditional Access policy that targets this app and requires MFA." -ForegroundColor Cyan
    }
    $result
}

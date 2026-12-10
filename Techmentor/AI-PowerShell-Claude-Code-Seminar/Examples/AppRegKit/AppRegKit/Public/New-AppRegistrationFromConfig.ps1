function New-AppRegistrationFromConfig {
    <#
    .SYNOPSIS
    Creates (or updates) an Entra app registration and its service principal from a config entry.
    .DESCRIPTION
    App registrations as code. Idempotent: finds the app by display name and updates it instead of
    creating a duplicate. Supports web redirect URIs, SPA redirect URIs, delegated and application
    Graph permissions by NAME, and an optional certificate credential created in your user store
    (non-exportable). Never creates client secrets. Writes the resulting IDs to a JSON file the
    app's own code can read. Supports -WhatIf.
    .EXAMPLE
    $cfg = Import-PowerShellDataFile .\config\apps.psd1
    New-AppRegistrationFromConfig -App $cfg.Apps[0] -OutputPath .\out -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][hashtable]$App,
        [string]$OutputPath = (Join-Path (Get-Location) 'out')
    )

    foreach ($key in 'DisplayName', 'SignInAudience') {
        if (-not $App.ContainsKey($key)) { throw "App config is missing '$key'." }
    }
    $name = $App.DisplayName

    $params = @{
        DisplayName            = $name
        SignInAudience         = $App.SignInAudience
        RequiredResourceAccess = Resolve-GraphPermission -Delegated $App.DelegatedPermissions -Application $App.ApplicationPermissions
    }
    if ($App.WebRedirectUris) { $params.Web = @{ RedirectUris = @($App.WebRedirectUris) } }
    if ($App.SpaRedirectUris) { $params.Spa = @{ RedirectUris = @($App.SpaRedirectUris) } }
    if ($App.PublicClientRedirectUris) {
        $params.PublicClient = @{ RedirectUris = @($App.PublicClientRedirectUris) }
        $params.IsFallbackPublicClient = [bool]$App.AllowDeviceCode
    }

    # The result goes in $appReg, not $app: PowerShell variable names ignore case, so $app IS the
    # [hashtable] $App parameter, and assigning a Graph object to it throws. Pester caught this one.
    $existing = Get-MgApplication -Filter "displayName eq '$name'" -ErrorAction Stop
    if (@($existing).Count -gt 1) { throw "More than one app is named '$name'. Fix that by hand first." }

    if ($existing) {
        if (-not $PSCmdlet.ShouldProcess($name, 'Update app registration')) { return }
        $params.Remove('DisplayName')
        Update-MgApplication -ApplicationId $existing.Id @params -ErrorAction Stop
        $appReg = Get-MgApplication -ApplicationId $existing.Id
        Write-Verbose "Updated $name ($($appReg.AppId))"
    }
    else {
        if (-not $PSCmdlet.ShouldProcess($name, 'Create app registration')) { return }
        $appReg = New-MgApplication @params -ErrorAction Stop
        Write-Verbose "Created $name ($($appReg.AppId))"
    }

    $sp = Get-MgServicePrincipal -Filter "appId eq '$($appReg.AppId)'" -ErrorAction Stop
    if (-not $sp) { $sp = New-MgServicePrincipal -AppId $appReg.AppId -ErrorAction Stop }

    $thumbprint = $null
    if ($App.CreateCertificate) {
        $cert = New-SelfSignedCertificate -Subject "CN=$name" -CertStoreLocation 'Cert:\CurrentUser\My' `
            -KeyExportPolicy NonExportable -KeySpec Signature -KeyLength 2048 `
            -NotAfter (Get-Date).AddMonths($(if ($App.CertificateMonths) { [int]$App.CertificateMonths } else { 6 }))
        $keyCred = @{ Type = 'AsymmetricX509Cert'; Usage = 'Verify'; Key = $cert.RawData; DisplayName = "CN=$name" }
        Update-MgApplication -ApplicationId $appReg.Id -KeyCredentials @($keyCred) -ErrorAction Stop
        $thumbprint = $cert.Thumbprint
    }

    $result = [pscustomobject]@{
        DisplayName           = $name
        ApplicationObjectId   = $appReg.Id
        ClientId              = $appReg.AppId
        ServicePrincipalId    = $sp.Id
        TenantId              = (Get-MgContext).TenantId
        CertificateThumbprint = $thumbprint
        AdminConsentNeeded    = [bool]$App.ApplicationPermissions
    }

    New-Item -Path $OutputPath -ItemType Directory -Force | Out-Null
    $file = Join-Path $OutputPath ("{0}.json" -f ($name -replace '[^\w-]', '-'))
    $result | ConvertTo-Json | Set-Content -Path $file -Encoding UTF8
    $result
}

<#
.SYNOPSIS
    Entra ID framework for AD Realtime Reporting: creates, audits, rotates and removes the app registration
    that locks the desktop app to one user with MFA and a certificate-bound app identity.

.DESCRIPTION
    Menu-driven (or -Action for automation). Everything goes through Microsoft Graph REST
    (only the Microsoft.Graph.Authentication module is needed).

    Security model of what it creates:
      * Single-tenant app registration (AzureADMyOrg). No client secrets - ever.
      * App identity = self-signed certificate created in YOUR CurrentUser\My store with a NON-EXPORTABLE
        private key (TPM-backed "Microsoft Platform Crypto Provider" when available). Only the public key
        is uploaded to the app (keyCredentials). The desktop app signs its client assertion with that key.
      * Confidential client + authorization code + PKCE, loopback redirect on a fixed localhost port only.
      * Implicit grant off, no public-client flows, no app roles, no Graph application permissions.
      * Exposes one delegated scope (api://<appId>/access_as_user); token = v1 so it carries amr (MFA) claims.
      * Service principal: assignment REQUIRED, hidden from My Apps, ONLY the allowed user assigned.
      * Delegated consent granted for the allowed user only (consentType Principal), no tenant-wide consent.
      * App instance property lock: credentials/properties cannot be changed on the service principal.
      * No owners (only directory admins can change it).
      * Optional Conditional Access policy (Entra ID P1): this user + this app -> MFA (or phishing-resistant
        MFA) + sign-in frequency.
    Removal deletes the CA policy, service principal and app, then PERMANENTLY purges them from deleted items,
    deletes the local certificate and private key, wipes the app's token cache and leaves the desktop app
    locked (Config\entra.json marked Removed).

.EXAMPLE
    .\Manage-ADRTEntraApp.ps1                       # interactive menu (asks for the allowed user)
    .\Manage-ADRTEntraApp.ps1 -AllowedUpn alex@contoso.com -TenantId contoso.onmicrosoft.com
    .\Manage-ADRTEntraApp.ps1 -Action Create -AllowedUpn alex@contoso.com -TenantId contoso.onmicrosoft.com -Force
    .\Manage-ADRTEntraApp.ps1 -Action Verify
#>
[CmdletBinding()]
param(
    [ValidateSet('Menu', 'Prereqs', 'Create', 'ConditionalAccess', 'Verify', 'RotateCert', 'Remove', 'Status')]
    [string]$Action = 'Menu',
    [string]$AllowedUpn,   # the ONE account allowed to use the app; prompted for (or read from Config\entra.json) when omitted
    [string]$DisplayName = 'AD Realtime Reporting (Desktop)',
    [string]$TenantId,
    [ValidateRange(1024, 65535)][int]$RedirectPort = 47815,
    [ValidateRange(1, 24)][int]$CertValidityMonths = 12,
    [ValidateSet('Mfa', 'PhishingResistant')][string]$MfaStrength = 'Mfa',
    [ValidateRange(1, 24)][int]$SignInFrequencyHours = 8,
    [string]$ConfigPath,   # default: <script folder>\Config\entra.json, or %USERPROFILE%\ADRealtimeReporting\Config\entra.json when run from the installed (read-only) app
    [switch]$Force   # non-interactive -Action Create/RotateCert/Remove without prompts
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$GraphAppId = '00000003-0000-0000-c000-000000000000'
$OidcScopeIds = @{   # delegated Microsoft Graph OIDC scopes (no data permissions)
    openid         = '37f7f235-527c-4136-accd-4a02d197296e'
    profile        = '14dad69e-099b-42c9-810b-d002981feec1'
    offline_access = '7427e0e9-2fba-42fe-b0c0-848c9e6a8182'
}
$AuthStrengthIds = @{ Mfa = '00000000-0000-0000-0000-000000000002'; PhishingResistant = '00000000-0000-0000-0000-000000000004' }
$AppTag = 'ADRealtimeReporting'
$BaseScopes = @('Application.ReadWrite.All', 'AppRoleAssignment.ReadWrite.All', 'DelegatedPermissionGrant.ReadWrite.All', 'User.Read.All')
$CaScopes = @('Policy.Read.All', 'Policy.ReadWrite.ConditionalAccess')
# Installed app (MSI): the script lives in Program Files\...\resources\tracker, which is read-only. Use the same
# per-user folder the installed app reads (%USERPROFILE%\ADRealtimeReporting) for its config and log instead.
$WorkRoot = if ($PSScriptRoot -match '\\resources\\tracker$' -or $PSScriptRoot -like "$env:ProgramFiles*") { Join-Path $HOME 'ADRealtimeReporting' } else { $PSScriptRoot }
if (-not $ConfigPath) { $ConfigPath = Join-Path $WorkRoot 'Config\entra.json' }
$LogPath = Join-Path $WorkRoot 'Logs\entra-setup.log'
$TokenCachePath = Join-Path $env:APPDATA 'AD Realtime Reporting\entra-cache.bin'

# ------------------------------------------------------------------ output / logging
function Write-Log {
    param([string]$Message, [ValidateSet('Info', 'OK', 'Warn', 'Error', 'Step')][string]$Level = 'Info')
    $color = @{ Info = 'Gray'; OK = 'Green'; Warn = 'Yellow'; Error = 'Red'; Step = 'Cyan' }[$Level]
    $prefix = @{ Info = '   '; OK = ' + '; Warn = ' ! '; Error = ' x '; Step = '>> ' }[$Level]
    Write-Host "$prefix$Message" -ForegroundColor $color
    try {
        $null = New-Item -ItemType Directory -Force -Path (Split-Path $LogPath)
        Add-Content -Path $LogPath -Value ('{0:u} [{1}] {2}' -f (Get-Date).ToUniversalTime(), $Level, $Message)
    } catch { }
}
function Read-Confirm([string]$Prompt) { (Read-Host "$Prompt [y/N]") -match '^(y|yes)$' }

# ------------------------------------------------------------------ local state (Config\entra.json - no secrets in it)
function Get-State {
    if (Test-Path $ConfigPath) { return (Get-Content $ConfigPath -Raw | ConvertFrom-Json) }
    return $null
}
function Save-State([hashtable]$Values) {
    $state = [ordered]@{}
    $old = Get-State
    if ($old) { foreach ($p in $old.PSObject.Properties) { $state[$p.Name] = $p.Value } }
    foreach ($k in $Values.Keys) { $state[$k] = $Values[$k] }
    $state['UpdatedUtc'] = (Get-Date).ToUniversalTime().ToString('o')
    $null = New-Item -ItemType Directory -Force -Path (Split-Path $ConfigPath)
    $tmp = "$ConfigPath.tmp"
    $state | ConvertTo-Json -Depth 5 | Set-Content -Path $tmp -Encoding UTF8
    Move-Item -Path $tmp -Destination $ConfigPath -Force
    Write-Log "Saved app configuration to $ConfigPath" 'OK'
}

# ------------------------------------------------------------------ Graph
function Test-Prereqs {
    Write-Log 'Checking prerequisites' 'Step'
    Write-Log "PowerShell $($PSVersionTable.PSVersion) ($($PSVersionTable.PSEdition))"
    if (-not (Get-Module -ListAvailable Microsoft.Graph.Authentication)) {
        Write-Log 'Microsoft.Graph.Authentication module is not installed.' 'Warn'
        if ($Action -ne 'Menu' -or (Read-Confirm 'Install it now for the current user from the PowerShell Gallery?')) {
            Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Repository PSGallery -Force -AllowClobber
            Write-Log 'Microsoft.Graph.Authentication installed' 'OK'
        } else { throw 'Microsoft.Graph.Authentication is required.' }
    } else {
        $v = (Get-Module -ListAvailable Microsoft.Graph.Authentication | Sort-Object Version -Descending | Select-Object -First 1).Version
        Write-Log "Microsoft.Graph.Authentication $v" 'OK'
    }
    Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
    $user = [Security.Principal.WindowsIdentity]::GetCurrent().Name
    Write-Log "The certificate will be created in the CurrentUser store of '$user'. Run the desktop app as this same Windows user." 'Info'
}

function Connect-ADRTGraph([string[]]$Scopes) {
    Import-Module Microsoft.Graph.Authentication -ErrorAction Stop
    $ctx = Get-MgContext
    $missing = @(if ($ctx) { $Scopes | Where-Object { $ctx.Scopes -notcontains $_ } } else { $Scopes })
    if ($ctx -and $missing.Count -eq 0) { return $ctx }
    $all = @(@($Scopes) + @(if ($ctx) { $ctx.Scopes }) | Where-Object { $_ } | Select-Object -Unique)
    Write-Log "Connecting to Microsoft Graph (delegated, this PowerShell session only): $($all -join ', ')" 'Step'
    $p = @{ Scopes = $all; ContextScope = 'Process'; NoWelcome = $true }
    if ($TenantId) { $p.TenantId = $TenantId }
    $null = Connect-MgGraph @p
    $ctx = Get-MgContext
    if (-not $ctx) { throw 'Microsoft Graph sign-in did not complete.' }
    Write-Log "Connected as $($ctx.Account) to tenant $($ctx.TenantId)" 'OK'
    return $ctx
}

function Invoke-Graph {
    param([string]$Method = 'GET', [Parameter(Mandatory)][string]$Uri, $Body, [int]$Retries = 6)
    $p = @{ Method = $Method; Uri = $Uri; OutputType = 'PSObject' }
    if ($null -ne $Body) { $p.Body = ($Body | ConvertTo-Json -Depth 20 -Compress); $p.ContentType = 'application/json' }
    for ($i = 1; ; $i++) {
        try { return Invoke-MgGraphRequest @p }
        catch {
            $msg = $_.Exception.Message
            # new objects take a few seconds to replicate inside Entra ID
            if ($i -lt $Retries -and $msg -match 'does not exist|NotFound|404|Request_ResourceNotFound|referenced object|InvalidResource|429|TooManyRequests') {
                Start-Sleep -Seconds ([math]::Min(30, 3 * $i)); continue
            }
            throw
        }
    }
}

function Get-AllowedUser {
    $u = Invoke-Graph -Uri "v1.0/users/$([uri]::EscapeDataString($AllowedUpn))?`$select=id,userPrincipalName,displayName,accountEnabled"
    if (-not $u.accountEnabled) { throw "User $AllowedUpn is disabled." }
    Write-Log "Allowed user: $($u.displayName) <$($u.userPrincipalName)> ($($u.id))" 'OK'
    return $u
}

function Find-App {
    $state = Get-State
    if ($state -and $state.PSObject.Properties['AppObjectId'] -and $state.AppObjectId -and -not $state.Removed) {
        try { return Invoke-Graph -Uri "v1.0/applications/$($state.AppObjectId)" -Retries 1 } catch { }
    }
    $f = [uri]::EscapeDataString("displayName eq '$($DisplayName.Replace("'", "''"))'")
    $r = Invoke-Graph -Uri "v1.0/applications?`$filter=$f"
    $apps = @($r.value | Where-Object { $_.tags -contains $AppTag })
    if ($apps.Count -gt 1) { Write-Log "More than one app named '$DisplayName' is tagged $AppTag. Using the newest." 'Warn' }
    return ($apps | Sort-Object createdDateTime -Descending | Select-Object -First 1)
}
function Get-AppSp([string]$AppId) { (Invoke-Graph -Uri "v1.0/servicePrincipals?`$filter=appId eq '$AppId'").value | Select-Object -First 1 }

# ------------------------------------------------------------------ certificate (non-exportable private key)
function New-AppCertificate {
    Write-Log 'Creating self-signed certificate (non-exportable private key)' 'Step'
    $subject = "CN=ADRealtimeReporting-$($AllowedUpn.Split('@')[0])"
    $common = @{
        Subject           = $subject
        FriendlyName      = "AD Realtime Reporting Entra app ($AllowedUpn)"
        CertStoreLocation = 'Cert:\CurrentUser\My'
        KeyExportPolicy   = 'NonExportable'
        KeyAlgorithm      = 'RSA'
        KeyLength         = 2048
        HashAlgorithm     = 'SHA256'
        KeyUsage          = 'DigitalSignature'
        NotBefore         = (Get-Date).AddMinutes(-5)
        NotAfter          = (Get-Date).AddMonths($CertValidityMonths)
        TextExtension     = @('2.5.29.37={text}1.3.6.1.5.5.7.3.2')   # EKU: client authentication
    }
    $cert = $null
    try {
        $cert = New-SelfSignedCertificate @common -Provider 'Microsoft Platform Crypto Provider'
        Write-Log 'Private key is protected by the TPM (Microsoft Platform Crypto Provider)' 'OK'
    } catch {
        Write-Log "TPM key provider not available ($($_.Exception.Message.Split([Environment]::NewLine)[0])). Using the software key storage provider." 'Warn'
        $cert = New-SelfSignedCertificate @common -Provider 'Microsoft Software Key Storage Provider'
    }
    # prove the key works for signing before we register it
    $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
    $null = $rsa.SignData([byte[]](1, 2, 3), [System.Security.Cryptography.HashAlgorithmName]::SHA256, [System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
    Write-Log "Certificate $($cert.Thumbprint) valid until $($cert.NotAfter.ToString('yyyy-MM-dd'))" 'OK'
    return $cert
}
function Remove-LocalCertificate([string]$Thumbprint) {
    if (-not $Thumbprint) { return }
    $path = "Cert:\CurrentUser\My\$Thumbprint"
    if (-not (Test-Path $path)) { Write-Log "Local certificate $Thumbprint already gone" 'Info'; return }
    $cert = Get-Item $path
    try {
        $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($cert)
        if ($rsa -is [System.Security.Cryptography.RSACng]) { $rsa.Key.Delete() }   # destroy the private key itself
    } catch { Write-Log "Could not delete the key container directly: $($_.Exception.Message)" 'Warn' }
    $store = [System.Security.Cryptography.X509Certificates.X509Store]::new('My', 'CurrentUser')
    $store.Open('ReadWrite'); $store.Remove($cert); $store.Close()
    Write-Log "Deleted local certificate and private key $Thumbprint" 'OK'
}
function Get-KeyCredential($Cert) {
    @{
        type          = 'AsymmetricX509Cert'
        usage         = 'Verify'
        key           = [Convert]::ToBase64String($Cert.RawData)   # public certificate only
        displayName   = $Cert.Subject
        startDateTime = $Cert.NotBefore.ToUniversalTime().ToString('o')
        endDateTime   = $Cert.NotAfter.ToUniversalTime().ToString('o')
    }
}

# ------------------------------------------------------------------ create
function New-AppRegistration {
    Test-Prereqs
    $ctx = Connect-ADRTGraph $BaseScopes
    $user = Get-AllowedUser
    $existing = Find-App
    if ($existing) { throw "App '$($existing.displayName)' ($($existing.appId)) already exists. Use Verify, RotateCert or Remove." }

    Write-Host ''
    Write-Host "  Tenant        : $($ctx.TenantId)"
    Write-Host "  App name      : $DisplayName"
    Write-Host "  Allowed user  : $AllowedUpn (only this account)"
    Write-Host "  Redirect URI  : http://localhost:$RedirectPort/auth/callback"
    Write-Host "  App credential: self-signed certificate, non-exportable key, $CertValidityMonths months"
    Write-Host ''
    if (-not $Force -and -not (Read-Confirm 'Create the app registration with these settings?')) { return }

    $cert = New-AppCertificate
    $created = @{}
    try {
        Write-Log 'Creating the app registration' 'Step'
        $scopeId = [guid]::NewGuid().ToString()
        $app = Invoke-Graph -Method POST -Uri 'v1.0/applications' -Body @{
            displayName            = $DisplayName
            description            = "Desktop app access for $AllowedUpn only. Managed by Manage-ADRTEntraApp.ps1."
            notes                  = "Created $(Get-Date -Format u) by $($ctx.Account). Certificate-bound confidential client; do not add secrets."
            signInAudience         = 'AzureADMyOrg'
            tags                   = @($AppTag)
            isFallbackPublicClient = $false
            web                    = @{
                redirectUris          = @("http://localhost:$RedirectPort/auth/callback")
                implicitGrantSettings = @{ enableIdTokenIssuance = $false; enableAccessTokenIssuance = $false }
            }
            api                    = @{
                requestedAccessTokenVersion = 1
                oauth2PermissionScopes      = @(@{
                        id = $scopeId; value = 'access_as_user'; type = 'Admin'; isEnabled = $true
                        adminConsentDisplayName = 'Use AD Realtime Reporting'
                        adminConsentDescription = 'Allows the signed-in user to use the AD Realtime Reporting desktop app.'
                    })
            }
            keyCredentials         = @(Get-KeyCredential $cert)
            passwordCredentials    = @()
        }
        $created.App = $app.id
        Write-Log "App registration created: appId $($app.appId)" 'OK'

        Invoke-Graph -Method PATCH -Uri "v1.0/applications/$($app.id)" -Body @{
            identifierUris         = @("api://$($app.appId)")
            requiredResourceAccess = @(
                @{ resourceAppId = $GraphAppId; resourceAccess = @($OidcScopeIds.Values | ForEach-Object { @{ id = $_; type = 'Scope' } }) },
                @{ resourceAppId = $app.appId; resourceAccess = @(@{ id = $scopeId; type = 'Scope' }) }
            )
        } | Out-Null
        Write-Log "Exposed scope api://$($app.appId)/access_as_user; requested only openid, profile, offline_access" 'OK'

        try {
            Invoke-Graph -Method PATCH -Uri "v1.0/applications/$($app.id)" -Body @{ servicePrincipalLockConfiguration = @{ isEnabled = $true; allProperties = $true } } | Out-Null
            Write-Log 'App instance property lock enabled (all properties)' 'OK'
        } catch { Write-Log "Could not enable the app instance property lock: $($_.Exception.Message)" 'Warn' }

        Write-Log 'Creating the service principal (assignment required, hidden)' 'Step'
        $sp = Invoke-Graph -Method POST -Uri 'v1.0/servicePrincipals' -Body @{
            appId                     = $app.appId
            appRoleAssignmentRequired = $true
            tags                      = @('HideApp', 'WindowsAzureActiveDirectoryIntegratedApp', $AppTag)
            notes                     = "Only $AllowedUpn may sign in. Managed by Manage-ADRTEntraApp.ps1."
        }
        $created.Sp = $sp.id
        Write-Log "Service principal $($sp.id)" 'OK'

        Invoke-Graph -Method POST -Uri "v1.0/servicePrincipals/$($sp.id)/appRoleAssignedTo" -Body @{
            principalId = $user.id; resourceId = $sp.id; appRoleId = '00000000-0000-0000-0000-000000000000'
        } | Out-Null
        Write-Log "Assigned $AllowedUpn (the only assignment)" 'OK'

        $graphSp = Get-AppSp $GraphAppId
        Invoke-Graph -Method POST -Uri 'v1.0/oauth2PermissionGrants' -Body @{
            clientId = $sp.id; consentType = 'Principal'; principalId = $user.id; resourceId = $graphSp.id; scope = 'openid profile offline_access'
        } | Out-Null
        Invoke-Graph -Method POST -Uri 'v1.0/oauth2PermissionGrants' -Body @{
            clientId = $sp.id; consentType = 'Principal'; principalId = $user.id; resourceId = $sp.id; scope = 'access_as_user'
        } | Out-Null
        Write-Log "Consent granted for $AllowedUpn only (no tenant-wide consent)" 'OK'

        Save-State @{
            Enforce = $true; Removed = $false; RequireMfa = $true
            TenantId = $ctx.TenantId; ClientId = $app.appId; Authority = "https://login.microsoftonline.com/$($ctx.TenantId)"
            AllowedUpn = $user.userPrincipalName; AllowedObjectId = $user.id
            Scope = "api://$($app.appId)/access_as_user"; RedirectUri = "http://localhost:$RedirectPort/auth/callback"
            CertThumbprint = $cert.Thumbprint; CertNotAfter = $cert.NotAfter.ToUniversalTime().ToString('o')
            AppObjectId = $app.id; ServicePrincipalId = $sp.id; DisplayName = $DisplayName
            ConditionalAccessPolicyId = $null
        }
    } catch {
        Write-Log "Creation failed: $($_.Exception.Message)" 'Error'
        Write-Log 'Rolling back the partially created objects' 'Warn'
        if ($created.Sp) { try { Invoke-Graph -Method DELETE -Uri "v1.0/servicePrincipals/$($created.Sp)" -Retries 2 | Out-Null } catch { } }
        if ($created.App) {
            try { Invoke-Graph -Method DELETE -Uri "v1.0/applications/$($created.App)" -Retries 2 | Out-Null; Invoke-Graph -Method DELETE -Uri "v1.0/directory/deletedItems/$($created.App)" -Retries 4 | Out-Null } catch { }
        }
        Remove-LocalCertificate $cert.Thumbprint
        throw
    }

    Write-Host ''
    Write-Log 'App registration complete.' 'OK'
    if ($Action -eq 'Menu' -and (Read-Confirm 'Create the Conditional Access policy that requires MFA for this app now? (needs Entra ID P1)')) { Set-MfaPolicy }
    else {
        Write-Log 'No Conditional Access policy: the desktop app still REJECTS any sign-in that did not use MFA.' 'Warn'
        Write-Log "To make MFA happen on every sign-in without Entra ID P1, set per-user MFA to 'Enforced' for $AllowedUpn (Entra admin center > Users > Per-user MFA). Security defaults alone do not prompt for MFA on every sign-in." 'Warn'
    }
}

# ------------------------------------------------------------------ Conditional Access
function Set-MfaPolicy {
    $state = Get-State
    if (-not $state -or $state.Removed) { throw 'Create the app registration first.' }
    Connect-ADRTGraph ($BaseScopes + $CaScopes) | Out-Null
    $name = "ADRT - Require MFA - $DisplayName"
    $grant = @{ operator = 'OR' }
    $grant.authenticationStrength = @{ id = $AuthStrengthIds[$MfaStrength] }
    $body = @{
        displayName   = $name
        state         = 'enabled'
        conditions    = @{
            clientAppTypes = @('all')
            applications   = @{ includeApplications = @($state.ClientId) }
            users          = @{ includeUsers = @($state.AllowedObjectId) }
        }
        grantControls = $grant
        sessionControls = @{ signInFrequency = @{ isEnabled = $true; type = 'hours'; value = $SignInFrequencyHours; frequencyInterval = 'timeBased'; authenticationType = 'primaryAndSecondaryAuthentication' } }
    }
    $existingId = if ($state.PSObject.Properties['ConditionalAccessPolicyId']) { $state.ConditionalAccessPolicyId } else { $null }
    try {
        if ($existingId) {
            Invoke-Graph -Method PATCH -Uri "v1.0/identity/conditionalAccess/policies/$existingId" -Body $body | Out-Null
            Write-Log "Updated Conditional Access policy '$name'" 'OK'
        } else {
            $p = Invoke-Graph -Method POST -Uri 'v1.0/identity/conditionalAccess/policies' -Body $body
            Save-State @{ ConditionalAccessPolicyId = $p.id }
            Write-Log "Created Conditional Access policy '$name' ($($p.id))" 'OK'
        }
        Write-Log "Grant: $MfaStrength authentication strength; sign-in frequency every $SignInFrequencyHours h; scope: $($state.AllowedUpn) + this app only" 'Info'
    } catch {
        Write-Log "Conditional Access policy failed: $($_.Exception.Message)" 'Error'
        Write-Log 'This needs Entra ID P1 and the Conditional Access Administrator (or Security Administrator) role.' 'Warn'
    }
}

# ------------------------------------------------------------------ verify / audit
function Test-AppSecurity {
    $state = Get-State
    Connect-ADRTGraph ($BaseScopes + $CaScopes) | Out-Null
    $app = Find-App
    if (-not $app) { Write-Log 'No app registration found.' 'Warn'; return }
    $sp = Get-AppSp $app.appId
    $rows = [System.Collections.Generic.List[object]]::new()
    $check = { param($name, $ok, $detail) $rows.Add([pscustomobject]@{ Result = $(if ($ok) { 'PASS' } else { 'FAIL' }); Check = $name; Detail = $detail }) }

    & $check 'Single tenant' ($app.signInAudience -eq 'AzureADMyOrg') $app.signInAudience
    & $check 'No client secrets' (@($app.passwordCredentials).Count -eq 0) "$(@($app.passwordCredentials).Count) secret(s)"
    $keys = @($app.keyCredentials)
    & $check 'Exactly one certificate credential' ($keys.Count -eq 1) "$($keys.Count) certificate(s)"
    $local = if ($state -and $state.CertThumbprint) { Get-Item "Cert:\CurrentUser\My\$($state.CertThumbprint)" -ErrorAction SilentlyContinue }
    & $check 'Local certificate present with private key' ([bool]($local -and $local.HasPrivateKey)) $(if ($local) { "$($local.Thumbprint) expires $($local.NotAfter.ToString('yyyy-MM-dd'))" } else { 'missing' })
    if ($local) {
        $daysLeft = ($local.NotAfter - (Get-Date)).Days
        & $check 'Certificate not near expiry (>30 days)' ($daysLeft -gt 30) "$daysLeft days left"
        # customKeyIdentifier = SHA-1 thumbprint; Graph returns it base64-encoded (Edm.Binary)
        $remoteThumbs = @($keys | ForEach-Object { if ($_.customKeyIdentifier) { $k = [string]$_.customKeyIdentifier; if ($k -match '^[0-9A-Fa-f]{40}$') { $k.ToUpper() } else { try { [BitConverter]::ToString([Convert]::FromBase64String($k)).Replace('-', '') } catch { $k } } } })
        & $check 'Local certificate matches the registered one' ($remoteThumbs -contains $local.Thumbprint.ToUpper()) ($remoteThumbs -join ', ')
        try {
            $rsa = [System.Security.Cryptography.X509Certificates.RSACertificateExtensions]::GetRSAPrivateKey($local)
            $exportable = $true; try { $null = $rsa.ExportParameters($true) } catch { $exportable = $false }
            & $check 'Private key is non-exportable' (-not $exportable) $(if ($rsa -is [System.Security.Cryptography.RSACng]) { $rsa.Key.Provider.Provider } else { $rsa.GetType().Name })
        } catch { & $check 'Private key is non-exportable' $false $_.Exception.Message }
    }
    & $check 'Implicit grant disabled' (-not $app.web.implicitGrantSettings.enableIdTokenIssuance -and -not $app.web.implicitGrantSettings.enableAccessTokenIssuance) ''
    & $check 'Public client flows disabled' (-not $app.isFallbackPublicClient) ''
    $uris = @($app.web.redirectUris) + @($app.publicClient.redirectUris) + @($app.spa.redirectUris) | Where-Object { $_ }
    & $check 'Only a localhost redirect URI' (@($uris).Count -eq 1 -and $uris[0] -like 'http://localhost:*') ($uris -join ', ')
    & $check 'No app roles / application permissions' (@($app.appRoles).Count -eq 0 -and -not ($app.requiredResourceAccess.resourceAccess | Where-Object type -eq 'Role')) ''
    $lock = $app.PSObject.Properties['servicePrincipalLockConfiguration'] | ForEach-Object { $_.Value }
    & $check 'App instance property lock' ([bool]($lock -and $lock.isEnabled)) $(if ($lock) { "allProperties=$($lock.allProperties)" } else { 'not set' })
    $owners = (Invoke-Graph -Uri "v1.0/applications/$($app.id)/owners").value
    & $check 'No owners (admins only)' (@($owners).Count -eq 0) (($owners | ForEach-Object { $_.userPrincipalName }) -join ', ')
    if ($sp) {
        & $check 'Assignment required' ([bool]$sp.appRoleAssignmentRequired) ''
        & $check 'Hidden from My Apps' ($sp.tags -contains 'HideApp') ''
        $assigned = (Invoke-Graph -Uri "v1.0/servicePrincipals/$($sp.id)/appRoleAssignedTo").value
        $onlyUser = @($assigned).Count -eq 1 -and $state -and $assigned[0].principalId -eq $state.AllowedObjectId
        & $check 'Only the allowed user is assigned' $onlyUser (($assigned | ForEach-Object { "$($_.principalDisplayName) ($($_.principalType))" }) -join ', ')
        $grants = (Invoke-Graph -Uri "v1.0/oauth2PermissionGrants?`$filter=clientId eq '$($sp.id)'").value
        & $check 'No tenant-wide consent' (-not ($grants | Where-Object consentType -eq 'AllPrincipals')) (($grants | ForEach-Object { "$($_.consentType):$($_.scope)" }) -join '; ')
        $spSecrets = @($sp.passwordCredentials).Count + @($sp.keyCredentials).Count
        & $check 'No credentials on the service principal' ($spSecrets -eq 0) "$spSecrets"
    } else { & $check 'Service principal exists' $false 'missing' }
    $caId = if ($state -and $state.PSObject.Properties['ConditionalAccessPolicyId']) { $state.ConditionalAccessPolicyId } else { $null }
    if ($caId) {
        try {
            $ca = Invoke-Graph -Uri "v1.0/identity/conditionalAccess/policies/$caId" -Retries 1
            & $check 'Conditional Access MFA policy enabled' ($ca.state -eq 'enabled') "$($ca.displayName): $($ca.state)"
        } catch { & $check 'Conditional Access MFA policy enabled' $false 'policy not found or no permission' }
    } else { & $check 'Conditional Access MFA policy enabled' $false 'not created (menu option 3)' }
    $rows | Format-Table -AutoSize -Wrap | Out-Host
    $fails = @($rows | Where-Object Result -eq 'FAIL').Count
    Write-Log "Security verification: $($rows.Count - $fails) passed, $fails failed" $(if ($fails) { 'Warn' } else { 'OK' })
}

# ------------------------------------------------------------------ rotate certificate
function Update-AppCertificate {
    $state = Get-State
    if (-not $state -or $state.Removed) { throw 'No app registration in Config\entra.json.' }
    Connect-ADRTGraph $BaseScopes | Out-Null
    $app = Find-App; if (-not $app) { throw 'App registration not found in Entra ID.' }
    if (-not $Force -and -not (Read-Confirm 'Replace the app certificate with a new one (the old one stops working immediately)?')) { return }
    $old = $state.CertThumbprint
    $cert = New-AppCertificate
    try {
        Invoke-Graph -Method PATCH -Uri "v1.0/applications/$($app.id)" -Body @{ keyCredentials = @(Get-KeyCredential $cert) } | Out-Null
    } catch { Remove-LocalCertificate $cert.Thumbprint; throw }
    Save-State @{ CertThumbprint = $cert.Thumbprint; CertNotAfter = $cert.NotAfter.ToUniversalTime().ToString('o') }
    Write-Log "Certificate rotated. Old $old -> new $($cert.Thumbprint)" 'OK'
    Remove-LocalCertificate $old
}

# ------------------------------------------------------------------ remove (secure teardown)
function Remove-AppRegistration {
    $state = Get-State
    Connect-ADRTGraph ($BaseScopes + $CaScopes) | Out-Null
    $app = Find-App
    $sp = if ($app) { Get-AppSp $app.appId } else { $null }
    $caId = if ($state -and $state.PSObject.Properties['ConditionalAccessPolicyId']) { $state.ConditionalAccessPolicyId } else { $null }
    if (-not $app -and -not $caId -and -not ($state -and $state.CertThumbprint)) { Write-Log 'Nothing to remove.' 'Info'; return }

    Write-Host ''
    Write-Host '  This will PERMANENTLY remove:' -ForegroundColor Yellow
    if ($caId) { Write-Host "   - Conditional Access policy $caId" }
    if ($sp) { Write-Host "   - Service principal $($sp.id) (assignments and consent grants with it)" }
    if ($app) { Write-Host "   - App registration '$($app.displayName)' appId $($app.appId) - purged from deleted items (no restore)" }
    if ($state -and $state.CertThumbprint) { Write-Host "   - Local certificate and private key $($state.CertThumbprint)" }
    Write-Host "   - The desktop app's cached tokens ($TokenCachePath)"
    Write-Host '   The desktop app stays LOCKED afterwards (Config\entra.json is marked Removed).' -ForegroundColor Yellow
    Write-Host ''
    $expect = if ($app) { $app.displayName } else { 'REMOVE' }
    $typed = if ($Force -and $Action -ne 'Menu') { $expect } else { Read-Host "Type '$expect' to confirm" }
    if ($typed -cne $expect) { Write-Log 'Removal cancelled.' 'Warn'; return }

    if ($caId) {
        try { Invoke-Graph -Method DELETE -Uri "v1.0/identity/conditionalAccess/policies/$caId" -Retries 1 | Out-Null; Write-Log 'Conditional Access policy deleted' 'OK' }
        catch { Write-Log "Conditional Access policy: $($_.Exception.Message)" 'Warn' }
    }
    if ($sp) {
        Invoke-Graph -Method DELETE -Uri "v1.0/servicePrincipals/$($sp.id)" | Out-Null
        Write-Log 'Service principal deleted' 'OK'
        try { Invoke-Graph -Method DELETE -Uri "v1.0/directory/deletedItems/$($sp.id)" -Retries 4 | Out-Null; Write-Log 'Service principal purged from deleted items' 'OK' }
        catch { Write-Log 'Service principal not in deleted items (already hard-deleted)' 'Info' }
    }
    if ($app) {
        Invoke-Graph -Method DELETE -Uri "v1.0/applications/$($app.id)" | Out-Null
        Write-Log 'App registration deleted' 'OK'
        Invoke-Graph -Method DELETE -Uri "v1.0/directory/deletedItems/$($app.id)" -Retries 8 | Out-Null
        Write-Log 'App registration permanently purged from deleted items' 'OK'
    }
    if ($state -and $state.CertThumbprint) { Remove-LocalCertificate $state.CertThumbprint }
    if (Test-Path $TokenCachePath) { Remove-Item $TokenCachePath -Force; Write-Log 'Desktop app token cache deleted' 'OK' }
    Save-State @{ Removed = $true; Enforce = $true; CertThumbprint = $null; ConditionalAccessPolicyId = $null; RemovedUtc = (Get-Date).ToUniversalTime().ToString('o') }
    Write-Log 'Removal complete. Delete Config\entra.json only if you want the desktop app to run without Entra sign-in.' 'OK'
}

function Resolve-AllowedUpn {
    # Nothing tenant-specific is built in: the allowed account comes from -AllowedUpn, this installation's
    # Config\entra.json, or a prompt (menu mode). Non-interactive Create/ConditionalAccess/RotateCert need -AllowedUpn.
    $upnPattern = '^[^@\s]+@[^@\s]+\.[^@\s]+$'
    if (-not $script:AllowedUpn) {
        $s = Get-State
        if ($s -and -not $s.Removed -and $s.PSObject.Properties['AllowedUpn'] -and $s.AllowedUpn) {
            $script:AllowedUpn = [string]$s.AllowedUpn
            Write-Log "Allowed user from $ConfigPath : $script:AllowedUpn" 'Info'
        }
    }
    if (-not $script:AllowedUpn -and $Action -ne 'Menu') {
        if ($Action -in 'Status', 'Prereqs', 'Verify', 'Remove') { return }   # these work from the saved config
        throw 'Pass -AllowedUpn <user@yourtenant> (the only account that will be allowed to use the app).'
    }
    while (-not $script:AllowedUpn) {
        Write-Host ''
        Write-Host '  Which Entra ID account should be the ONLY one allowed to use the app?' -ForegroundColor Cyan
        $in = (Read-Host '  User principal name (e.g. alex@contoso.com)').Trim()
        if ($in -match $upnPattern) { $script:AllowedUpn = $in } else { Write-Host '  That is not a valid UPN.' -ForegroundColor Yellow }
    }
    if ($script:AllowedUpn -notmatch $upnPattern) { throw "'$script:AllowedUpn' is not a valid user principal name." }
}
# ------------------------------------------------------------------ status / menu
function Show-Status {
    $s = Get-State
    if (-not $s) { Write-Log "No configuration yet ($ConfigPath)" 'Info'; return }
    $s | Format-List | Out-Host
    $ctx = Get-MgContext -ErrorAction SilentlyContinue
    Write-Log $(if ($ctx) { "Graph session: $($ctx.Account) @ $($ctx.TenantId)" } else { 'Graph session: not connected' }) 'Info'
}
function Show-Menu {
    while ($true) {
        $s = Get-State
        $state = if (-not $s) { 'not created' } elseif ($s.Removed) { 'removed' } else { "appId $($s.ClientId)" }
        Write-Host ''
        Write-Host '  ===============================================================' -ForegroundColor DarkCyan
        Write-Host '   AD Realtime Reporting - Entra ID app registration framework' -ForegroundColor Cyan
        Write-Host "   User: $AllowedUpn   App: $state" -ForegroundColor Gray
        Write-Host '  ===============================================================' -ForegroundColor DarkCyan
        Write-Host '   1  Check prerequisites'
        Write-Host '   2  Create app registration (cert-bound, locked to the user)'
        Write-Host "   3  Create/update Conditional Access MFA policy ($MfaStrength, ${SignInFrequencyHours}h)"
        Write-Host '   4  Verify security configuration'
        Write-Host '   5  Rotate app certificate'
        Write-Host '   6  Show local configuration'
        Write-Host '   7  REMOVE app registration (secure teardown)' -ForegroundColor Yellow
        Write-Host '   8  Disconnect from Microsoft Graph'
        Write-Host '   Q  Quit'
        $c = Read-Host '  Select'
        try {
            switch ($c) {
                '1' { Test-Prereqs }
                '2' { New-AppRegistration }
                '3' { Set-MfaPolicy }
                '4' { Test-AppSecurity }
                '5' { Update-AppCertificate }
                '6' { Show-Status }
                '7' { Remove-AppRegistration }
                '8' { if (Get-MgContext) { Disconnect-MgGraph | Out-Null }; Write-Log 'Disconnected' 'OK' }
                { $_ -match '^[qQ]$' } { if (Get-MgContext) { Disconnect-MgGraph | Out-Null }; return }
                default { Write-Host '  Unknown option' -ForegroundColor Yellow }
            }
        } catch { Write-Log $_.Exception.Message 'Error' }
    }
}

Resolve-AllowedUpn
switch ($Action) {
    'Menu' { Show-Menu }
    'Prereqs' { Test-Prereqs }
    'Create' { New-AppRegistration }
    'ConditionalAccess' { Set-MfaPolicy }
    'Verify' { Test-AppSecurity }
    'RotateCert' { Update-AppCertificate }
    'Remove' { Remove-AppRegistration }
    'Status' { Show-Status }
}

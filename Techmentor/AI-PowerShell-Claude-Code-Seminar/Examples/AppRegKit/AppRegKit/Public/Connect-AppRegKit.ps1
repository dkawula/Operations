function Connect-AppRegKit {
    <#
    .SYNOPSIS
    Signs in to Microsoft Graph as YOU (MSAL, MFA applies) and makes you confirm the tenant.
    .DESCRIPTION
    Recipe 1 (right-tenant gate) + recipe 3 (named, MFA-backed sign-in). Interactive sign-in only:
    no client secrets, no stored passwords. Prints account and tenant, then requires you to type
    the tenant's display name before anything can change. Refuses tenants matching -BlockedPattern.
    .EXAMPLE
    Connect-AppRegKit -Scopes Application.ReadWrite.All
    .EXAMPLE
    Connect-AppRegKit -Scopes AuditLog.Read.All -UseDeviceCode
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string[]]$Scopes,
        [string]$TenantId,
        [string]$ClientId,
        [switch]$UseDeviceCode,
        [string[]]$BlockedPattern = @('PROD', 'Production')
    )

    $connect = @{ Scopes = $Scopes; NoWelcome = $true; ErrorAction = 'Stop' }
    if ($TenantId)      { $connect.TenantId = $TenantId }
    if ($ClientId)      { $connect.ClientId = $ClientId }
    if ($UseDeviceCode) { $connect.UseDeviceCode = $true }
    Connect-MgGraph @connect

    $ctx = Get-MgContext
    $org = Get-MgOrganization -Property DisplayName, Id -ErrorAction Stop | Select-Object -First 1

    Write-Host ''
    Write-Host '  Signed in to Microsoft Graph' -ForegroundColor Cyan
    Write-Host ("  Account : {0}" -f $ctx.Account)
    Write-Host ("  Tenant  : {0}  ({1})" -f $org.DisplayName, $org.Id)
    Write-Host ("  Scopes  : {0}" -f ($ctx.Scopes -join ', '))
    Write-Host ''

    foreach ($pattern in $BlockedPattern) {
        if ($org.DisplayName -match [regex]::Escape($pattern)) {
            Disconnect-MgGraph | Out-Null
            throw "Tenant '$($org.DisplayName)' matches blocked pattern '$pattern'. Disconnected."
        }
    }

    $typed = Read-Host "Type the tenant name exactly to continue"
    if ($typed -cne $org.DisplayName) {
        Disconnect-MgGraph | Out-Null
        throw 'Tenant name did not match. Disconnected; nothing was changed.'
    }

    [pscustomobject]@{ Account = $ctx.Account; TenantId = $org.Id; TenantName = $org.DisplayName }
}

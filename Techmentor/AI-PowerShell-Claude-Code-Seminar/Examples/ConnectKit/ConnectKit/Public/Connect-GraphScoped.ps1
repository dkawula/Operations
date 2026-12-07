function Connect-GraphScoped {
    <#
    .SYNOPSIS
    Connects to Microsoft Graph with ONLY the scopes from config, for this process only, and warns about extra consented scopes.
    .EXAMPLE
    Connect-GraphScoped -ConfigPath ./config/ConnectKit.psd1 -Access Read -DeviceCode
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$ConfigPath,
        [ValidateSet('Read', 'Act')][string]$Access = 'Read',
        [switch]$DeviceCode
    )
    $cfg = Import-ConnectConfig -Path $ConfigPath
    $scopes = @($cfg.GraphScopes[$Access])
    $p = @{ Scopes = $scopes; TenantId = $cfg.TenantId; ContextScope = 'Process'; NoWelcome = $true }
    if ($DeviceCode) { $p.UseDeviceCode = $true }
    Connect-MgGraph @p
    $ctx = Get-MgContext
    if (-not $ctx) { throw 'Connect-MgGraph returned no context.' }
    $missing = $scopes | Where-Object { $_ -notin $ctx.Scopes }
    if ($missing) { throw "Consent is missing for: $($missing -join ', '). Ask an admin, don't widen the scopes." }
    $extra = $ctx.Scopes | Where-Object { $_ -notin $scopes }
    if ($extra) { Write-Warning "Token also carries previously consented scopes: $($extra -join ', '). Review consent for this app." }
    Write-ConnectionLog -LogPath $cfg.LogPath -Entry @{ event = 'graph-connect'; user = $ctx.Account; tenant = $ctx.TenantId; access = $Access; scopes = ($scopes -join ' ') }
    [pscustomobject]@{ Account = $ctx.Account; TenantId = $ctx.TenantId; Access = $Access; Scopes = $scopes; ExtraScopes = @($extra) }
}

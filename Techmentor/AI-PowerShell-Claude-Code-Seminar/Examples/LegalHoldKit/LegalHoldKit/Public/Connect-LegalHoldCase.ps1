function Connect-LegalHoldCase {
    <#
    .SYNOPSIS
    Signs in for one case: Graph through the 'Seminar - Legal Hold Case' app with only the case's scopes,
    plus Exchange Online for holds, forwarding and delegates. Logs who, when and which scopes. Never logs tokens.
    .EXAMPLE
    Connect-LegalHoldCase -ConfigPath ./config/LegalHold.Config.psd1
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$ConfigPath, [switch]$SkipExchange)
    $cfg = Import-LegalHoldConfig -Path $ConfigPath
    if (-not $cfg.TenantId -or -not $cfg.ClientId) { throw 'Fill in TenantId and ClientId in the config (your TEST tenant and the Lab 4 app).' }

    Connect-MgGraph -TenantId $cfg.TenantId -ClientId $cfg.ClientId -Scopes $cfg.Scopes -NoWelcome
    $ctx = Get-MgContext
    $missing = @($cfg.Scopes | Where-Object { $ctx.Scopes -notcontains $_ })
    if ($missing) { throw "Signed in, but the token is missing: $($missing -join ', '). Grant consent on the app, then retry." }
    if (-not $SkipExchange) { Connect-ExchangeOnline -ShowBanner:$false }

    Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'connect'; account = $ctx.Account; tenant = $ctx.TenantId; scopes = @($ctx.Scopes); exchange = -not $SkipExchange }
    [pscustomobject]@{ Account = $ctx.Account; TenantId = $ctx.TenantId; Scopes = @($ctx.Scopes); Exchange = -not $SkipExchange }
}

function Connect-LabTenant {
    <#
    .SYNOPSIS
    The safe sign-in: isolated profile, MFA sign-in (browser or device code), context banner, typed subscription, MFA proof, log line.
    .EXAMPLE
    Connect-LabTenant -ConfigPath ./config/ConnectKit.psd1 -DeviceCode
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)][string]$ConfigPath,
        [switch]$DeviceCode,
        [string]$Subscription,
        [string]$TypedName
    )
    $cfg = Import-ConnectConfig -Path $ConfigPath
    $previous = Use-IsolatedAzProfile -Name $cfg.ProfileName
    try {
        $login = @('login', '--tenant', $cfg.TenantId)
        if ($DeviceCode) { $login += '--use-device-code' }
        if ($PSCmdlet.ShouldProcess($cfg.TenantId, 'az login')) { Invoke-AzCli -Arguments $login | Out-Null }
        if ($Subscription) { Invoke-AzCli -Arguments @('account', 'set', '--subscription', $Subscription) | Out-Null }
        $ctx = Get-AzContextSummary
        $assert = @{ Context = $ctx; DenyList = $cfg.DenySubscriptions; ExpectedTenantId = $cfg.TenantId }
        if ($PSBoundParameters.ContainsKey('TypedName')) { $assert.TypedName = $TypedName }
        Assert-SafeSubscription @assert | Out-Null
        $mfa = Test-MfaToken -MfaMethods $cfg.MfaMethods -Require
        Write-ConnectionLog -LogPath $cfg.LogPath -Entry @{
            event = 'signin'; user = $ctx.User; tenant = $ctx.TenantId; subscription = $ctx.SubscriptionName
            authMethods = $mfa.AuthMethods; deviceCode = [bool]$DeviceCode; profile = $ctx.Profile
        }
        $ctx | Add-Member -NotePropertyName AuthMethods -NotePropertyValue $mfa.AuthMethods -PassThru |
            Add-Member -NotePropertyName PreviousProfile -NotePropertyValue $previous -PassThru
    } catch {
        Use-IsolatedAzProfile -Restore $previous
        throw
    }
}

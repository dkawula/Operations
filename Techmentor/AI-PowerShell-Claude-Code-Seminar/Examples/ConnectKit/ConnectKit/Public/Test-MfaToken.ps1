function Test-MfaToken {
    <#
    .SYNOPSIS
    Proves the current sign-in used multi-factor authentication, from the token's amr claim.
    .DESCRIPTION
    Returns an object with the user, tenant, auth methods and IsMfa. With -Require it throws when the sign-in was single-factor.
    #>
    [CmdletBinding()]
    param(
        [string]$Token,
        [string[]]$MfaMethods = @('mfa', 'ngcmfa', 'fido', 'rsa'),
        [switch]$Require
    )
    if (-not $Token) { $Token = Get-AzAccessToken }
    $c = ConvertFrom-JwtPayload -Token $Token
    $amr = @($c.amr)
    $isMfa = [bool]($amr | Where-Object { $_ -in $MfaMethods })
    $r = [pscustomobject]@{
        User        = if ($c.upn) { $c.upn } elseif ($c.unique_name) { $c.unique_name } else { $c.oid }
        TenantId    = $c.tid
        AuthMethods = $amr -join ','
        IsMfa       = $isMfa
        Expires     = [DateTimeOffset]::FromUnixTimeSeconds([long]$c.exp).UtcDateTime
    }
    if ($Require -and -not $isMfa) { throw "Sign-in for $($r.User) was not multi-factor (amr: $($r.AuthMethods)). Sign in again with MFA." }
    $r
}

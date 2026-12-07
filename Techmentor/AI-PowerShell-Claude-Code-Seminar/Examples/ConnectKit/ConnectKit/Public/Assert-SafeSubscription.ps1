function Assert-SafeSubscription {
    <#
    .SYNOPSIS
    Shows the context and refuses to go on unless the subscription is not deny-listed AND you type its name exactly.
    .DESCRIPTION
    Exists because of a real near-miss: az was still signed in to a customer subscription from an earlier job.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][pscustomobject]$Context,
        [string[]]$DenyList = @('*prod*', '*production*', '*customer*'),
        [string]$ExpectedTenantId,
        [string]$TypedName
    )
    Write-Information ("Signed in as {0}`n  Tenant:       {1}`n  Subscription: {2} ({3})`n  az profile:   {4}" -f `
        $Context.User, $Context.TenantId, $Context.SubscriptionName, $Context.SubscriptionId, $Context.Profile) -InformationAction Continue
    if ($ExpectedTenantId -and $Context.TenantId -ne $ExpectedTenantId) {
        throw "Wrong tenant: signed in to $($Context.TenantId), config expects $ExpectedTenantId. Nothing was changed."
    }
    foreach ($p in $DenyList) {
        if ($Context.SubscriptionName -like $p) { throw "Subscription '$($Context.SubscriptionName)' matches deny pattern '$p'. Refusing." }
    }
    if (-not $PSBoundParameters.ContainsKey('TypedName')) { $TypedName = Read-ConfirmName -Prompt 'Type the subscription name to continue' }
    if ($TypedName -cne $Context.SubscriptionName) { throw "Typed name does not match '$($Context.SubscriptionName)'. Nothing was changed." }
    $true
}

function Assert-ClassroomLabTarget {
    <#
    .SYNOPSIS
        Gate before anything is created or deleted: deny-listed subscriptions are refused, and you type the
        subscription name you are about to spend money in.
    .DESCRIPTION
        Born from a real near-miss: az was still signed in to a CUSTOMER subscription from an earlier job,
        and a lab build was one Enter key away from landing there.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [pscustomobject]$Context,
        [Parameter(Mandatory)] [string[]]$DenyList,
        [string]$TypedName,
        [switch]$SkipTypedName
    )
    foreach ($pattern in $DenyList) {
        if ($Context.SubscriptionName -like $pattern -or $Context.SubscriptionId -like $pattern) {
            throw "Subscription '$($Context.SubscriptionName)' matches deny pattern '$pattern'. Switch with: az account set --subscription <lab subscription>"
        }
    }
    Write-Information "az is signed in as $($Context.User) to subscription '$($Context.SubscriptionName)' ($($Context.SubscriptionId))." -InformationAction Continue
    if ($SkipTypedName) { return $true }
    if (-not $TypedName) { $TypedName = Read-Host -Prompt 'Type the subscription NAME to continue' }
    if ($TypedName -cne $Context.SubscriptionName) { throw 'Typed name does not match. Nothing was changed.' }
    $true
}

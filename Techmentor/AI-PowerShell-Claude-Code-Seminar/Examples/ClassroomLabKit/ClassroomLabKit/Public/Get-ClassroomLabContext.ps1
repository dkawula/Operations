function Get-ClassroomLabContext {
    <#
    .SYNOPSIS
        Who and where az is signed in right now. Always look before you build.
    .EXAMPLE
        Get-ClassroomLabContext
    #>
    [CmdletBinding()]
    param()
    $a = Invoke-AzCli -Arguments @('account', 'show')
    [pscustomobject]@{ SubscriptionName = $a.name; SubscriptionId = $a.id; TenantId = $a.tenantId; User = $a.user.name }
}

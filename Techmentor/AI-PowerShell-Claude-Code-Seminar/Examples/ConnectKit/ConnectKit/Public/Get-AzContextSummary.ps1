function Get-AzContextSummary {
    <#
    .SYNOPSIS
    Who am I, in which tenant and subscription, in which az profile? One object, ready for a banner.
    #>
    [CmdletBinding()] param()
    $a = Invoke-AzCli -Arguments @('account', 'show')
    [pscustomobject]@{
        User             = $a.user.name
        TenantId         = $a.tenantId
        SubscriptionName = $a.name
        SubscriptionId   = $a.id
        Profile          = if ($env:AZURE_CONFIG_DIR) { $env:AZURE_CONFIG_DIR } else { '(default ~/.azure)' }
    }
}

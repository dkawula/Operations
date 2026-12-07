function Assert-AzLabFence {
    <#
    .SYNOPSIS
        The fence around the lab. Nothing is built or deleted unless the resource group is the lab's own.
    .DESCRIPTION
        Build: if the resource group already exists, it must carry the tag createdBy=AzLabKit. An existing
        group that someone else made (maybe production) is never built into.
        Delete: the group must exist, carry createdBy=AzLabKit and purpose=training, have NO resource locks,
        and NO virtual network in it may be peered to another network (a peered lab is connected to
        something real, so a person removes the peering by hand first).
    .EXAMPLE
        Assert-AzLabFence -Config $cfg -Action Delete
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [ValidateSet('Build', 'Delete')] [string]$Action
    )
    $rg = $Config.ResourceGroup
    $exists = [bool](Invoke-AzCli -Arguments @('group', 'exists', '--name', $rg))
    if (-not $exists) {
        if ($Action -eq 'Delete') { throw "Resource group '$rg' does not exist. Nothing to delete." }
        return $true
    }
    $group = Invoke-AzCli -Arguments @('group', 'show', '--name', $rg)
    $tags = $group.tags
    if (-not $tags -or $tags.createdBy -ne 'AzLabKit') {
        throw "Resource group '$rg' exists but was not created by AzLabKit (no createdBy=AzLabKit tag). Refusing to $($Action.ToLower()) anything in it. Pick a new lab name in config."
    }
    if ($Action -eq 'Delete') {
        if ($tags.purpose -ne 'training') { throw "Resource group '$rg' is not tagged purpose=training. Refusing to delete it." }
        $locks = @(Invoke-AzCli -Arguments @('lock', 'list', '--resource-group', $rg))
        if ($locks.Count -gt 0) { throw "Resource group '$rg' has $($locks.Count) lock(s). Someone protected it on purpose. Refusing to delete it." }
        $vnets = @(Invoke-AzCli -Arguments @('network', 'vnet', 'list', '--resource-group', $rg))
        $peered = @($vnets | Where-Object { @($_.virtualNetworkPeerings).Count -gt 0 })
        if ($peered.Count -gt 0) {
            throw "VNet '$($peered[0].name)' in '$rg' is peered to another network. Remove the peering by hand, then run Remove-AzLab again."
        }
    }
    $true
}

function Assert-ClassroomLabFence {
    <#
    .SYNOPSIS
        The fence around each lab. Nothing is built into, changed in or deleted from a resource group the kit didn't make.
    .DESCRIPTION
        Build/Change: if the group exists it must carry createdBy=ClassroomLabKit (Change also needs it to exist).
        Delete: it must exist, carry createdBy=ClassroomLabKit and purpose=training, have NO locks,
        and no VNet in it may be peered to anything (a peered lab is connected to something real).
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$ResourceGroup,
        [Parameter(Mandatory)] [ValidateSet('Build', 'Change', 'Delete')] [string]$Action
    )
    if ($ResourceGroup -notmatch '^rg-[a-z0-9-]*lab[a-z0-9-]*$') { throw "'$ResourceGroup' doesn't look like a lab resource group (rg-...lab...). Refusing." }
    $exists = [bool](Invoke-AzCli -Arguments @('group', 'exists', '--name', $ResourceGroup))
    if (-not $exists) {
        if ($Action -ne 'Build') { throw "Resource group '$ResourceGroup' does not exist." }
        return $true
    }
    $tags = (Invoke-AzCli -Arguments @('group', 'show', '--name', $ResourceGroup)).tags
    if (-not $tags -or $tags.createdBy -ne 'ClassroomLabKit') {
        throw "Resource group '$ResourceGroup' exists but was not created by ClassroomLabKit (no createdBy=ClassroomLabKit tag). Refusing to touch it."
    }
    if ($Action -eq 'Delete') {
        if ($tags.purpose -ne 'training') { throw "'$ResourceGroup' is not tagged purpose=training. Refusing to delete it." }
        $locks = @(Invoke-AzCli -Arguments @('lock', 'list', '--resource-group', $ResourceGroup))
        if ($locks.Count -gt 0) { throw "'$ResourceGroup' has $($locks.Count) lock(s). Someone protected it on purpose. Refusing to delete it." }
        $vnets = @(Invoke-AzCli -Arguments @('network', 'vnet', 'list', '--resource-group', $ResourceGroup))
        if (@($vnets | Where-Object { @($_.virtualNetworkPeerings).Count -gt 0 }).Count -gt 0) {
            throw "A VNet in '$ResourceGroup' is peered to another network. Remove the peering by hand first."
        }
    }
    $true
}

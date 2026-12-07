function Remove-AzLab {
    <#
    .SYNOPSIS
        Deletes the whole lab resource group, and nothing else. Gates: deny-listed subscription, the group must
        carry createdBy=AzLabKit and purpose=training, no locks, no peered VNets, and you type the name back.
    .EXAMPLE
        Remove-AzLab -ConfigPath .\config\AzLab.psd1
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [string]$TypedResourceGroup
    )
    $cfg = Import-AzLabConfig -Path $ConfigPath
    $ctx = Get-AzLabContext
    foreach ($pattern in $cfg.DenySubscriptions) {
        if ($ctx.SubscriptionName -like $pattern) { throw "Refusing to delete anything in '$($ctx.SubscriptionName)' (matches '$pattern')." }
    }
    $null = Assert-AzLabFence -Config $cfg -Action Delete
    $inside = @(Invoke-AzCli -Arguments @('resource', 'list', '--resource-group', $cfg.ResourceGroup))
    Write-Information "$($cfg.ResourceGroup) holds $($inside.Count) resource(s): $((@($inside.name) | Select-Object -First 10) -join ', ')" -InformationAction Continue
    if (-not $PSCmdlet.ShouldProcess("$($cfg.ResourceGroup) in '$($ctx.SubscriptionName)'", 'DELETE resource group and everything in it')) { return }
    if (-not $TypedResourceGroup) { $TypedResourceGroup = Read-Host -Prompt "Type '$($cfg.ResourceGroup)' to delete it" }
    if ($TypedResourceGroup -cne $cfg.ResourceGroup) { throw 'Typed name does not match. Nothing was deleted.' }
    $null = Invoke-AzCli -Arguments @('group', 'delete', '--name', $cfg.ResourceGroup, '--yes', '--no-wait')
    Write-Information "Delete of $($cfg.ResourceGroup) started. Check with Get-AzLabStatus." -InformationAction Continue
}

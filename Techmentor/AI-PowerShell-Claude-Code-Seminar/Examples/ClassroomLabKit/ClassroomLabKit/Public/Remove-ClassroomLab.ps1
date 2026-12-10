function Remove-ClassroomLab {
    <#
    .SYNOPSIS
        Deletes lab resource groups, and nothing else. Gates: deny-listed subscription; each group must carry
        createdBy=ClassroomLabKit and purpose=training, have no locks and no peered VNet; you type a confirmation.
    .EXAMPLE
        Remove-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -Lab lab03
    .EXAMPLE
        Remove-ClassroomLab -ConfigPath .\config\ClassroomLab.psd1 -All
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High', DefaultParameterSetName = 'Some')]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [Parameter(Mandatory, ParameterSetName = 'Some')] [string[]]$Lab,
        [Parameter(Mandatory, ParameterSetName = 'All')] [switch]$All,
        [string]$TypedConfirmation
    )
    $cfg = Import-ClassroomLabConfig -Path $ConfigPath
    $ctx = Get-ClassroomLabContext
    $null = Assert-ClassroomLabTarget -Context $ctx -DenyList $cfg.DenySubscriptions -SkipTypedName
    $targets = @($cfg.Labs | Where-Object { $All -or $_.Name -in $Lab } | ForEach-Object { (Get-ClassroomLabPlan -Config $cfg -Lab $_).ResourceGroup })
    $targets = @($targets | Where-Object { [bool](Invoke-AzCli -Arguments @('group', 'exists', '--name', $_)) })
    if (-not $targets) { Write-Information 'No lab resource groups exist. Nothing to delete.' -InformationAction Continue; return }
    foreach ($rg in $targets) { $null = Assert-ClassroomLabFence -ResourceGroup $rg -Action Delete }
    foreach ($rg in $targets) {
        $inside = @(Invoke-AzCli -Arguments @('resource', 'list', '--resource-group', $rg))
        Write-Information "$rg holds $($inside.Count) resource(s)" -InformationAction Continue
    }
    if (-not $PSCmdlet.ShouldProcess("$($targets -join ', ') in '$($ctx.SubscriptionName)'", 'DELETE resource groups and everything in them')) { return }
    $expected = if ($targets.Count -eq 1) { $targets[0] } else { "DELETE $($targets.Count) LABS" }
    if (-not $TypedConfirmation) { $TypedConfirmation = Read-Host -Prompt "Type '$expected' to delete" }
    if ($TypedConfirmation -cne $expected) { throw 'Typed confirmation does not match. Nothing was deleted.' }
    foreach ($rg in $targets) {
        $null = Invoke-AzCli -Arguments @('group', 'delete', '--name', $rg, '--yes', '--no-wait')
        Write-Information "Delete of $rg started." -InformationAction Continue
    }
}

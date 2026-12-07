function New-AzLab {
    <#
    .SYNOPSIS
        Builds the lab inside its own fence: a NEW tagged resource group, its own private VNet (never peered), one Windows Server 2025 VM, RDP locked to your IP, auto-shutdown.
    .EXAMPLE
        New-AzLab -ConfigPath .\config\AzLab.psd1 -WhatIf
    .EXAMPLE
        New-AzLab -ConfigPath .\config\AzLab.psd1 -AdminPassword (Read-Host -AsSecureString 'VM admin password')
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [Parameter(Mandatory)] [securestring]$AdminPassword,
        [string]$TypedSubscriptionName
    )
    $cfg = Import-AzLabConfig -Path $ConfigPath
    $ctx = Get-AzLabContext
    $null = Assert-AzLabTarget -Context $ctx -DenyList $cfg.DenySubscriptions -TypedName $TypedSubscriptionName
    $myIp = Get-MyPublicIp
    $expires = (Get-Date).AddDays([int]$cfg.ExpiresInDays).ToString('yyyy-MM-dd')
    $tags = @("owner=$($cfg.Owner)", "purpose=training", "expires=$expires", 'createdBy=AzLabKit')
    $rg = $cfg.ResourceGroup
    $null = Assert-AzLabFence -Config $cfg -Action Build      # never build into a group the kit didn't make

    if ($PSCmdlet.ShouldProcess("$rg in $($cfg.Location)", 'Create resource group')) {
        $null = Invoke-AzCli -Arguments (@('group', 'create', '--name', $rg, '--location', $cfg.Location, '--tags') + $tags)
    }
    if ($PSCmdlet.ShouldProcess("$($cfg.VnetName) $($cfg.VnetPrefix) in $rg", 'Create lab VNet')) {
        $null = Invoke-AzCli -Arguments (@('network', 'vnet', 'create', '--resource-group', $rg, '--name', $cfg.VnetName,
                '--address-prefixes', $cfg.VnetPrefix, '--subnet-name', $cfg.SubnetName, '--subnet-prefixes', $cfg.SubnetPrefix, '--tags') + $tags)
    }
    if ($PSCmdlet.ShouldProcess("$($cfg.VmName) ($($cfg.VmSize))", 'Create VM')) {
        $plain = [System.Net.NetworkCredential]::new('', $AdminPassword).Password
        try {
            $vmArgs = @(
                'vm', 'create', '--resource-group', $rg, '--name', $cfg.VmName, '--image', $cfg.Image,
                '--size', $cfg.VmSize, '--admin-username', $cfg.AdminUser, '--admin-password', $plain,
                '--vnet-name', $cfg.VnetName, '--subnet', $cfg.SubnetName, '--nsg', "$($cfg.VmName)NSG",
                '--public-ip-sku', 'Standard', '--nsg-rule', 'NONE', '--tags') + $tags
            $null = Invoke-AzCli -Arguments $vmArgs
        }
        finally { $plain = $null }
    }
    if ($PSCmdlet.ShouldProcess("RDP 3389 from $myIp only", 'Open NSG rule')) {
        $null = Invoke-AzCli -Arguments @(
            'network', 'nsg', 'rule', 'create', '--resource-group', $rg, '--nsg-name', "$($cfg.VmName)NSG",
            '--name', 'allow-rdp-from-me', '--priority', '100', '--source-address-prefixes', "$myIp/32",
            '--destination-port-ranges', '3389', '--access', 'Allow', '--protocol', 'Tcp')
    }
    if ($PSCmdlet.ShouldProcess("$($cfg.VmName) at $($cfg.AutoShutdownUtc) UTC", 'Set auto-shutdown')) {
        $null = Invoke-AzCli -Arguments @('vm', 'auto-shutdown', '--resource-group', $rg, '--name', $cfg.VmName, '--time', $cfg.AutoShutdownUtc)
    }
    Get-AzLabStatus -ConfigPath $ConfigPath -ErrorAction SilentlyContinue
}

function Set-ClassroomLabInstructorIp {
    <#
    .SYNOPSIS
        Your public IP changed (VPN, Global Secure Access, new network)? Point every lab's instructor RDP rule at the new one.
    .DESCRIPTION
        Replaces the source of the 'allow-rdp-instructor' rule on each lab's own NSG with ONE /32: the old address
        stops working, so a shared egress IP (a VPN or Global Secure Access edge) isn't left open. Students' rules are
        not touched. Check your IP in the same state you will connect from: https://api.ipify.org
        Safe while a build is running: the build talks to the VMs over run-command, not RDP.
    .EXAMPLE
        Set-ClassroomLabInstructorIp -ConfigPath .\config\ClassroomLab.psd1 -IpAddress 203.0.113.7
    .EXAMPLE
        Set-ClassroomLabInstructorIp -ConfigPath .\config\ClassroomLab.psd1 -IpAddress 203.0.113.7 -Lab lab00
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [Parameter(Mandatory)] [string]$IpAddress,
        [ValidatePattern('^lab\d{2}$')] [string[]]$Lab
    )
    $IpAddress = $IpAddress.Trim()
    if (-not (Test-PublicIPv4 -IpAddress $IpAddress)) { throw "'$IpAddress' is not a public IPv4 address. Open https://api.ipify.org and use what it shows." }
    $cfg = Import-ClassroomLabConfig -Path $ConfigPath
    $labs = @($cfg.Labs | Where-Object { -not $Lab -or $_.Name -in $Lab })
    if (-not $labs) { throw "No lab named $($Lab -join ', ') in the config." }
    $ctx = Get-ClassroomLabContext
    $null = Assert-ClassroomLabTarget -Context $ctx -DenyList $cfg.DenySubscriptions -SkipTypedName
    foreach ($entry in $labs) {
        $p = Get-ClassroomLabPlan -Config $cfg -Lab $entry
        try {
            $null = Assert-ClassroomLabFence -ResourceGroup $p.ResourceGroup -Action Change
            if ($PSCmdlet.ShouldProcess("allow-rdp-instructor on $($p.NsgName) in $($p.ResourceGroup)", "Set the RDP source to $IpAddress/32")) {
                $null = Invoke-AzCli -Arguments @('network', 'nsg', 'rule', 'update', '--resource-group', $p.ResourceGroup, '--nsg-name', $p.NsgName,
                    '--name', 'allow-rdp-instructor', '--source-address-prefixes', "$IpAddress/32")
                Write-Host "  $($entry.Name)  instructor RDP now from $IpAddress/32" -ForegroundColor Green
            }
        }
        catch { Write-Host "  $($entry.Name)  FAILED: $($_.Exception.Message)" -ForegroundColor Red }
    }
}

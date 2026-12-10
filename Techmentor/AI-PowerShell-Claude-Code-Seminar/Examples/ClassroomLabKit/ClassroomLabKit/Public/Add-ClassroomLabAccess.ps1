function Add-ClassroomLabAccess {
    <#
    .SYNOPSIS
        Lets one more address RDP into one lab: a /32 rule on that lab's NSG, nothing wider. Takes about a minute.
    .DESCRIPTION
        Students post their public IP (https://api.ipify.org) in the chat; you run this for their lab.
        Public IPv4 only. If the rule for that address is already there, nothing changes.
    .EXAMPLE
        Add-ClassroomLabAccess -ConfigPath .\config\ClassroomLab.psd1 -Lab lab03 -IpAddress 203.0.113.7
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [Parameter(Mandatory)] [ValidatePattern('^lab\d{2}$')] [string]$Lab,
        [Parameter(Mandatory)] [string]$IpAddress
    )
    $IpAddress = $IpAddress.Trim()
    if (-not (Test-PublicIPv4 -IpAddress $IpAddress)) { throw "'$IpAddress' is not a public IPv4 address. Ask the student to open https://api.ipify.org and send what it shows." }
    $cfg = Import-ClassroomLabConfig -Path $ConfigPath
    $entry = $cfg.Labs | Where-Object { $_.Name -eq $Lab }
    if (-not $entry) { throw "No lab '$Lab' in the config." }
    $p = Get-ClassroomLabPlan -Config $cfg -Lab $entry
    $ctx = Get-ClassroomLabContext
    $null = Assert-ClassroomLabTarget -Context $ctx -DenyList $cfg.DenySubscriptions -SkipTypedName
    $null = Assert-ClassroomLabFence -ResourceGroup $p.ResourceGroup -Action Change
    $rules = @(Invoke-AzCli -Arguments @('network', 'nsg', 'rule', 'list', '--resource-group', $p.ResourceGroup, '--nsg-name', $p.NsgName))
    $already = $rules | Where-Object { "$($_.sourceAddressPrefix) $($_.sourceAddressPrefixes -join ' ')" -match "(^|\s)$([regex]::Escape($IpAddress))(/32)?(\s|$)" }
    if ($already) { Write-Information "$IpAddress can already reach $Lab (rule $(@($already)[0].name))." -InformationAction Continue; return }
    $used = @($rules | ForEach-Object { [int]$_.priority })
    $priority = 110..199 | Where-Object { $_ -notin $used } | Select-Object -First 1
    if (-not $priority) { throw "No free rule priority left on $($p.NsgName)." }
    $name = 'allow-rdp-' + ($IpAddress -replace '\.', '-')
    if ($PSCmdlet.ShouldProcess("$($p.NsgName) in $($p.ResourceGroup)", "Allow RDP from $IpAddress/32 (priority $priority)")) {
        $null = Invoke-AzCli -Arguments @('network', 'nsg', 'rule', 'create', '--resource-group', $p.ResourceGroup, '--nsg-name', $p.NsgName,
            '--name', $name, '--priority', "$priority", '--access', 'Allow', '--protocol', 'Tcp', '--direction', 'Inbound',
            '--destination-port-ranges', '3389', '--source-address-prefixes', "$IpAddress/32")
        Write-Information "$Lab now accepts RDP from $IpAddress." -InformationAction Continue
    }
}

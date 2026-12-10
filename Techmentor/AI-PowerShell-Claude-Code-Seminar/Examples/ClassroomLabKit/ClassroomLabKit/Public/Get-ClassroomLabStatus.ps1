function Get-ClassroomLabStatus {
    <#
    .SYNOPSIS
        One row per lab: student, jumpbox public IP, power state of both VMs, and who may RDP in.
        -RdpFolder also writes a ready-to-open labNN.rdp file per lab to hand to the students.
    .EXAMPLE
        Get-ClassroomLabStatus -ConfigPath .\config\ClassroomLab.psd1 | Format-Table
    .EXAMPLE
        Get-ClassroomLabStatus -ConfigPath .\config\ClassroomLab.psd1 -RdpFolder .\rdp
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$ConfigPath,
        [string]$RdpFolder
    )
    $cfg = Import-ClassroomLabConfig -Path $ConfigPath
    if ($RdpFolder) { New-Item -ItemType Directory -Path $RdpFolder -Force | Out-Null }
    foreach ($l in $cfg.Labs) {
        $p = Get-ClassroomLabPlan -Config $cfg -Lab $l
        if (-not [bool](Invoke-AzCli -Arguments @('group', 'exists', '--name', $p.ResourceGroup))) {
            [pscustomobject]@{ Lab = $p.Name; Student = $p.Student; JumpboxIp = $null; Jumpbox = 'not built'; DC = 'not built'; RdpFrom = $null }
            continue
        }
        $vms = @(Invoke-AzCli -Arguments @('vm', 'list', '--resource-group', $p.ResourceGroup, '--show-details'))
        $jump = $vms | Where-Object { $_.name -eq $p.JumpName }
        $dc = $vms | Where-Object { $_.name -eq $p.DcName }
        $rules = @(Invoke-AzCli -Arguments @('network', 'nsg', 'rule', 'list', '--resource-group', $p.ResourceGroup, '--nsg-name', $p.NsgName) |
            Where-Object { $_.access -eq 'Allow' -and $_.direction -eq 'Inbound' })
        $from = @($rules | ForEach-Object { @($_.sourceAddressPrefix) + @($_.sourceAddressPrefixes) } | Where-Object { $_ }) | Sort-Object -Unique
        $ip = if ($jump) { $jump.publicIps } else { $null }
        if ($RdpFolder -and $ip) {
            @("full address:s:${ip}:3389", "username:s:$($cfg.NetbiosName.ToLower())\$($cfg.AdminUser)", 'prompt for credentials:i:1',
                'screen mode id:i:2', 'authentication level:i:0') | Set-Content -Path (Join-Path $RdpFolder "$($p.Name).rdp") -Encoding ascii
        }
        [pscustomobject]@{
            Lab       = $p.Name
            Student   = $p.Student
            JumpboxIp = $ip
            Jumpbox   = if ($jump) { $jump.powerState } else { 'missing' }
            DC        = if ($dc) { $dc.powerState } else { 'missing' }
            RdpFrom   = $from -join ', '
        }
    }
}

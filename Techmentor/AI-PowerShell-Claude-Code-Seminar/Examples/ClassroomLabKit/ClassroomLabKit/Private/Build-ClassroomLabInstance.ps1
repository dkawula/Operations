function Build-ClassroomLabInstance {
    <#
    .SYNOPSIS
        Builds (or finishes) ONE lab. Every step checks what already exists, so running it again repairs a half-built lab.
    .DESCRIPTION
        Called by New-ClassroomLab after all the gates have passed (subscription, typed name, password, IP).
        Returns one object per lab with Status = Ready or Failed at <step>; it never throws, so one bad lab
        doesn't stop the other five in a parallel build.
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [hashtable]$Config,
        [Parameter(Mandatory)] [hashtable]$Lab,
        [Parameter(Mandatory)] [string[]]$InstructorIps,
        [Parameter(Mandatory)] [securestring]$Password,
        [Parameter(Mandatory)] [string]$JumpImage,
        [string]$LogFolder,
        [int]$RebootWaitSeconds = 180
    )
    $p = Get-ClassroomLabPlan -Config $Config -Lab $Lab
    $rg = $p.ResourceGroup
    $log = { param($m, $k = 'Info') Write-LabLog -Lab $p.Name -Message $m -LogFolder $LogFolder -Kind $k }
    # Announce a long step, run it, report how long it really took.
    $timed = {
        param([string]$What, [string]$Expect, [scriptblock]$Do)
        & $log "START $What (usually $Expect)" 'Start'
        $sw = [System.Diagnostics.Stopwatch]::StartNew()
        $out = & $Do
        & $log ("DONE  $What in {0:mm\:ss}" -f $sw.Elapsed) 'Done'
        $out
    }
    $step = 'start'
    $guest = $script:GuestFolder
    $common = @{ DomainName = $Config.DomainName; NetbiosName = $Config.NetbiosName; AdminUser = $Config.AdminUser }
    $retryGuest = {
        param([string]$Name, [string]$Vm, [string]$Script, [hashtable]$Values, [hashtable]$Attach = @{}, [int]$Tries = 10)
        for ($i = 1; $i -le $Tries; $i++) {
            try {
                $r = Invoke-ClassroomGuestScript -ResourceGroup $rg -VmName $Vm -ScriptPath (Join-Path $guest $Script) -Values $Values -Password $Password -Attach $Attach
                if ($r.Ok) { return $r }
                $why = if ($r.Data) { $r.Data.state } else { ($r.StdErr + ' ' + $r.StdOut).Trim() }
                if ($r.Data -and -not $r.Data.retry) { throw "$Name failed in the VM: $why" }
                & $log "WAIT  $Name not done yet ($why), retry $i of $Tries in 60s" 'Wait'
            }
            catch {
                if ($_.Exception.Message -like '*failed in the VM*') { throw }
                & $log "WAIT  $Name could not start yet (VM restarting?), retry $i of $Tries in 60s" 'Wait'
            }
            Start-Sleep -Seconds 60
        }
        throw "$Name did not finish after $Tries tries. See C:\ClassroomLab\logs in $Vm."
    }
    try {
        $step = 'fence'
        $null = Assert-ClassroomLabFence -ResourceGroup $rg -Action Build
        $existing = @()
        if ([bool](Invoke-AzCli -Arguments @('group', 'exists', '--name', $rg))) {
            $existing = @(Invoke-AzCli -Arguments @('resource', 'list', '--resource-group', $rg) | ForEach-Object { $_.name })
        }
        $has = { param($n) $existing -contains $n }

        $step = 'resource group'
        if ($PSCmdlet.ShouldProcess("$rg in $($Config.Location)", 'Create lab resource group')) {
            $null = Invoke-AzCli -Arguments (@('group', 'create', '--name', $rg, '--location', $Config.Location, '--tags') + $p.Tags)
            & $log "resource group $rg ready"
        }

        $step = 'network'
        $sources = @($InstructorIps | ForEach-Object { "$_/32" })
        if ($PSCmdlet.ShouldProcess("$($p.NsgName): RDP from $($sources -join ', ')$(if ($p.StudentIp) { " and $($p.StudentIp)/32" })", 'Create NSG')) {
            if (-not (& $has $p.NsgName)) {
                $null = Invoke-AzCli -Arguments (@('network', 'nsg', 'create', '--resource-group', $rg, '--name', $p.NsgName, '--tags') + $p.Tags)
            }
            $null = Invoke-AzCli -Arguments (@('network', 'nsg', 'rule', 'create', '--resource-group', $rg, '--nsg-name', $p.NsgName,
                    '--name', 'allow-rdp-instructor', '--priority', '100', '--access', 'Allow', '--protocol', 'Tcp', '--direction', 'Inbound',
                    '--destination-port-ranges', '3389', '--source-address-prefixes') + $sources)
            if ($p.StudentIp) {
                $null = Invoke-AzCli -Arguments @('network', 'nsg', 'rule', 'create', '--resource-group', $rg, '--nsg-name', $p.NsgName,
                    '--name', 'allow-rdp-student', '--priority', '110', '--access', 'Allow', '--protocol', 'Tcp', '--direction', 'Inbound',
                    '--destination-port-ranges', '3389', '--source-address-prefixes', "$($p.StudentIp)/32")
            }
        }
        if ($PSCmdlet.ShouldProcess("$($p.VnetName) $($p.VnetPrefix), never peered", 'Create lab VNet')) {
            if (-not (& $has $p.VnetName)) {
                $null = Invoke-AzCli -Arguments (@('network', 'vnet', 'create', '--resource-group', $rg, '--name', $p.VnetName,
                        '--address-prefixes', $p.VnetPrefix, '--subnet-name', $p.SubnetName, '--subnet-prefixes', $p.SubnetPrefix, '--tags') + $p.Tags)
            }
            $null = Invoke-AzCli -Arguments @('network', 'vnet', 'subnet', 'update', '--resource-group', $rg, '--vnet-name', $p.VnetName,
                '--name', $p.SubnetName, '--network-security-group', $p.NsgName)
            & $log "network ready: $($p.VnetPrefix), RDP only from $($sources -join ', ')$(if ($p.StudentIp) { ", $($p.StudentIp)/32" })"
        }

        $step = 'virtual machines'
        if ($PSCmdlet.ShouldProcess("$($p.DcName) (no public IP) and $($p.JumpName) (public IP)", 'Create NICs and VMs')) {
            if (-not (& $has "$($p.DcName)-nic")) {
                $null = Invoke-AzCli -Arguments (@('network', 'nic', 'create', '--resource-group', $rg, '--name', "$($p.DcName)-nic",
                        '--vnet-name', $p.VnetName, '--subnet', $p.SubnetName, '--private-ip-address', $p.DcIp, '--tags') + $p.Tags)
            }
            if (-not (& $has $p.JumpPipName)) {
                $null = Invoke-AzCli -Arguments (@('network', 'public-ip', 'create', '--resource-group', $rg, '--name', $p.JumpPipName,
                        '--sku', 'Standard', '--allocation-method', 'Static', '--tags') + $p.Tags)
            }
            if (-not (& $has "$($p.JumpName)-nic")) {
                $null = Invoke-AzCli -Arguments (@('network', 'nic', 'create', '--resource-group', $rg, '--name', "$($p.JumpName)-nic",
                        '--vnet-name', $p.VnetName, '--subnet', $p.SubnetName, '--private-ip-address', $p.JumpIp,
                        '--public-ip-address', $p.JumpPipName, '--tags') + $p.Tags)
            }
            $plain = [System.Net.NetworkCredential]::new('', $Password).Password
            try {
                foreach ($vm in @(
                        # Server 2025 Azure Edition is a hotpatch image: Azure refuses later VM updates (even boot diagnostics)
                        # unless patching is platform-managed, so create it that way.
                        @{ Name = $p.DcName; Image = $Config.DcImage; Size = $Config.DcSize; Extra = @(@('--patch-mode', 'AutomaticByPlatform') + @(if ($Config.DcLicenseType) { '--license-type', $Config.DcLicenseType })) }
                        @{ Name = $p.JumpName; Image = $JumpImage; Size = $Config.JumpSize; Extra = @('--license-type', $Config.JumpLicenseType) })) {
                    if (& $has $vm.Name) { & $log "$($vm.Name) already exists"; continue }
                    $null = Invoke-AzCli -Arguments (@('vm', 'create', '--resource-group', $rg, '--name', $vm.Name, '--image', $vm.Image,
                            '--size', $vm.Size, '--nics', "$($vm.Name)-nic", '--admin-username', $Config.AdminUser, '--admin-password', $plain,
                            '--storage-sku', 'StandardSSD_LRS', '--no-wait') + $vm.Extra + @('--tags') + $p.Tags)
                    & $log "START create $($vm.Name) ($($vm.Size), $($vm.Image -replace '^.*?:.*?:(.*?):.*$', '$1'))" 'Start'
                }
            }
            finally { $plain = $null }
            & $log 'WAIT  for both VMs to finish provisioning (usually 3-6 min)' 'Wait'
            $sw = [System.Diagnostics.Stopwatch]::StartNew()
            foreach ($n in $p.DcName, $p.JumpName) {
                $null = Invoke-AzCli -Arguments @('vm', 'wait', '--resource-group', $rg, '--name', $n, '--created', '--timeout', '1800')
            }
            & $log ("DONE  both VMs are running ({0:mm\:ss})" -f $sw.Elapsed) 'Done'
            # Boot diagnostics (managed storage): the console screenshot + serial log in the portal, so you can SEE a
            # VM that is restarting, stuck at a prompt, or never came back. Idempotent.
            # Never fatal: a lab without a console screenshot is still a working lab.
            foreach ($n in $p.DcName, $p.JumpName) {
                try {
                    try { $null = Invoke-AzCli -Arguments @('vm', 'boot-diagnostics', 'enable', '--resource-group', $rg, '--name', $n) }
                    catch {
                        # A DC built before the kit set --patch-mode at create time: Azure refuses ANY update to a VM from a
                        # hotpatch image until its patch mode is AutomaticByPlatform. Set that once, then try again.
                        if ($_.Exception.Message -notlike '*AutomaticByPlatform*') { throw }
                        & $log "WAIT  $n predates platform patching: setting patch mode AutomaticByPlatform, then boot diagnostics" 'Wait'
                        $null = Invoke-AzCli -Arguments @('vm', 'update', '--resource-group', $rg, '--name', $n, '--set',
                            'osProfile.windowsConfiguration.enableAutomaticUpdates=true',
                            'osProfile.windowsConfiguration.patchSettings.patchMode=AutomaticByPlatform')
                        $null = Invoke-AzCli -Arguments @('vm', 'boot-diagnostics', 'enable', '--resource-group', $rg, '--name', $n)
                    }
                    & $log "boot diagnostics on for $n (portal: VM > Help > Boot diagnostics)"
                }
                catch { & $log "WAIT  boot diagnostics not set on $n ($($_.Exception.Message -replace '\s+', ' ')); the build carries on" 'Wait' }
            }
        }

        $step = 'promote domain controller'
        if ($PSCmdlet.ShouldProcess($p.DcName, "Promote to first DC of $($Config.DomainName)")) {
            $r = & $timed "promote $($p.DcName) to first DC of $($Config.DomainName): AD DS role + new forest, inside the VM" '5-8 min' {
                & $retryGuest 'DC promotion' $p.DcName 'Initialize-DomainController.ps1' $common @{} 5 }
            & $log "DC: $($r.Data.state)"
            if ($r.Data.state -eq 'promoted-rebooting') {
                & $log "WAIT  $($p.DcName) restarting as a domain controller ($RebootWaitSeconds s)" 'Wait'
                Start-Sleep -Seconds $RebootWaitSeconds
            }
        }

        $step = 'configure domain'
        if ($PSCmdlet.ShouldProcess($p.DcName, 'labadmin to Domain Admins, DNS forwarder, OUs, users, stale computers')) {
            $r = & $timed 'configure the domain: labadmin to Domain Admins, DNS forwarder, OUs, 20 users, 15 computers' '2-6 min (waits for AD to answer)' {
                & $retryGuest 'Domain setup' $p.DcName 'Initialize-LabDomain.ps1' $common @{} 15 }
            & $log "domain ready: $($r.Data.users) users, $($r.Data.computers) computers ($($r.Data.stale) never signed in: Lab 8 targets), DNS forwarder $($r.Data.forwarder)"
        }

        $step = 'point the VNet at the DC'
        if ($PSCmdlet.ShouldProcess($p.VnetName, "Use $($p.DcIp) as DNS")) {
            $null = Invoke-AzCli -Arguments @('network', 'vnet', 'update', '--resource-group', $rg, '--name', $p.VnetName, '--dns-servers', $p.DcIp)
        }

        $step = 'join jumpbox to the domain'
        if ($PSCmdlet.ShouldProcess($p.JumpName, "Join $($Config.DomainName)")) {
            $r = & $timed "join $($p.JumpName) to $($Config.DomainName)" '1-3 min' {
                & $retryGuest 'Domain join' $p.JumpName 'Join-LabDomain.ps1' ($common + @{ DcIp = $p.DcIp }) @{} 5 }
            & $log "jumpbox: $($r.Data.state)"
            if ($r.Data.state -eq 'joined-rebooting') {
                & $log "WAIT  $($p.JumpName) restarting into the domain" 'Wait'
                Start-Sleep -Seconds ([Math]::Min($RebootWaitSeconds, 120))
            }
        }

        $step = 'install tools and Claude Code'
        if ($PSCmdlet.ShouldProcess($p.JumpName, 'Install PowerShell 7, Git, VS Code, Node, Python, az, Pester, PSScriptAnalyzer, RSAT, Claude Code; clone repos')) {
            $values = $common + @{ Repos = ($Config.Repos -join ';') }
            $attach = @{ 'C:\ClassroomLab\Initialize-MyProfile.ps1' = (Join-Path $guest 'Initialize-MyProfile.ps1') }
            $r = & $timed 'install PS7, Git, VS Code, Node, Python, az, RSAT, Pester, PSSA, then Claude Code + repos as labadmin' '10-20 min' {
                & $retryGuest 'Tools' $p.JumpName 'Install-JumpboxTools.ps1' $values $attach 5 }
            foreach ($t in $r.Data.tools.PSObject.Properties) { & $log ("  {0,-36} {1}" -f $t.Name, $t.Value) $(if ("$($t.Value)" -like 'FAILED*') { 'Fail' } else { 'Info' }) }
        }

        $step = 'public IP'
        $ip = $null
        if (-not $WhatIfPreference) {
            $ip = (Invoke-AzCli -Arguments @('network', 'public-ip', 'show', '--resource-group', $rg, '--name', $p.JumpPipName)).ipAddress
            & $log "READY RDP to $ip as $($Config.NetbiosName.ToLower())\$($Config.AdminUser)" 'Done'
        }
        [pscustomobject]@{ Lab = $p.Name; Student = $p.Student; JumpboxIp = $ip; ResourceGroup = $rg; Status = $(if ($WhatIfPreference) { 'WhatIf' } else { 'Ready' }) }
    }
    catch {
        & $log "FAILED at '$step': $($_.Exception.Message)" 'Fail'
        [pscustomobject]@{ Lab = $p.Name; Student = $p.Student; JumpboxIp = $null; ResourceGroup = $rg; Status = "Failed at $step" }
    }
}

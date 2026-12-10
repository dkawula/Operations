#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# No Azure, no az CLI needed: every az call is mocked at Invoke-AzCli, and every call is recorded in $calls.

BeforeAll {
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'ClassroomLabKit\ClassroomLabKit.psd1') -Force
    $script:cfgPath = Join-Path $root 'config\ClassroomLab.psd1'
    $script:pw = ConvertTo-SecureString 'Test$$Only$$123' -AsPlainText -Force
    $script:labCtx = [pscustomobject]@{ name = 'Training Lab Sub'; id = '00000000-0000-0000-0000-000000000001'; tenantId = 't'; user = @{ name = 'instructor@lab.example' } }
    function script:New-Calls { $script:calls = [System.Collections.Generic.List[string]]::new() }
}

Describe 'Import-ClassroomLabConfig' {
    It 'loads six labs: lab00 for the instructor, lab01-lab05 for students' {
        $c = Import-ClassroomLabConfig -Path $cfgPath
        @($c.Labs).Count | Should -Be 6
        $c.Labs[0].Name | Should -Be 'lab00'
        $c.DomainName | Should -Be 'claude.lab'
    }
    It 'refuses a private address as a student IP' {
        $bad = Join-Path $TestDrive 'bad.psd1'
        (Get-Content $cfgPath -Raw) -replace "Name = 'lab01'; Student = 'Student 1'; StudentIp = ''", "Name = 'lab01'; Student = 'Student 1'; StudentIp = '192.168.1.20'" | Set-Content $bad
        { Import-ClassroomLabConfig -Path $bad } | Should -Throw '*not a public IPv4*'
    }
    It 'refuses a lab name that is not labNN' {
        $bad = Join-Path $TestDrive 'name.psd1'
        (Get-Content $cfgPath -Raw) -replace "Name = 'lab05'", "Name = 'payroll'" | Set-Content $bad
        { Import-ClassroomLabConfig -Path $bad } | Should -Throw '*lab00..lab99*'
    }
}

Describe 'Each lab is its own island' {
    It 'gives every lab its own resource group, VNet and non-overlapping address space' {
        InModuleScope ClassroomLabKit -Parameters @{ cfgPath = $cfgPath } {
            $c = Import-ClassroomLabConfig -Path $cfgPath
            $plans = $c.Labs | ForEach-Object { Get-ClassroomLabPlan -Config $c -Lab $_ }
            @($plans.ResourceGroup | Select-Object -Unique).Count | Should -Be 6
            @($plans.VnetPrefix | Select-Object -Unique).Count | Should -Be 6
            $plans[3].ResourceGroup | Should -Be 'rg-claudelab-lab03'
            $plans[3].VnetPrefix | Should -Be '10.103.0.0/16'
            $plans[3].DcIp | Should -Be '10.103.1.10'
        }
    }
}

Describe 'Test-PublicIPv4' {
    It 'accepts <ip> = <ok>' -ForEach @(
        @{ ip = '203.0.113.7'; ok = $true }, @{ ip = '10.1.2.3'; ok = $false }, @{ ip = '172.20.0.1'; ok = $false },
        @{ ip = '192.168.0.5'; ok = $false }, @{ ip = '0.0.0.0'; ok = $false }, @{ ip = '100.64.1.1'; ok = $false },
        @{ ip = '999.1.1.1'; ok = $false }, @{ ip = '0.0.0.0/0'; ok = $false }, @{ ip = '*'; ok = $false }) {
        InModuleScope ClassroomLabKit -Parameters @{ ip = $ip; ok = $ok } { Test-PublicIPv4 -IpAddress $ip | Should -Be $ok }
    }
}

Describe 'Format-AzArgument (secrets never reach the screen or a log)' {
    It 'masks the value after --admin-password' {
        InModuleScope ClassroomLabKit {
            $s = Format-AzArgument -Arguments @('vm', 'create', '--admin-username', 'labadmin', '--admin-password', 'Pw$$Secret$$1', '--size', 'x')
            $s | Should -Not -Match 'Secret'
            $s | Should -Match '--admin-password \*\*\*\*'
            $s | Should -Match '--admin-username labadmin'
        }
    }
}

Describe 'New-ClassroomLab' {
    BeforeEach {
        New-Calls
        $script:guestFiles = [System.Collections.Generic.List[string]]::new()
        Mock -ModuleName ClassroomLabKit Get-MyPublicIp { '203.0.113.10' }
        Mock -ModuleName ClassroomLabKit Start-Sleep { }
        Mock -ModuleName ClassroomLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            switch -Wildcard ($Arguments -join ' ') {
                'account show*' { return $script:labCtx }
                'group exists*' { return $false }
                'vm image list-skus*' { return @(@{ name = 'win11-24h2-pro' }, @{ name = 'win11-25h2-pro' }, @{ name = 'win11-25h2-ent' }) }
                'vm list-usage*' { return @(@{ name = @{ value = 'cores' }; limit = 100; currentValue = 0 }) }
                'vm run-command invoke*' {
                    $file = ($Arguments | Where-Object { $_ -like '@*' }).Substring(1)
                    $script:guestFiles.Add((Get-Content $file -Raw))
                    $state = switch -Wildcard ($script:guestFiles[-1]) {
                        '*Install-ADDSForest*' { 'promoted-rebooting' }
                        '*Add-Computer*' { 'joined-rebooting' }
                        default { 'ready' }
                    }
                    return @{ value = @(@{ code = 'ComponentStatus/StdOut/succeeded'; message = "noise`nCLABRESULT:{""ok"":true,""state"":""$state"",""users"":20,""computers"":12,""stale"":6,""tools"":{""Git"":""installed""}}" }) }
                }
                'network public-ip show*' { return @{ ipAddress = '198.51.100.21' } }
            }
        }
    }
    It 'creates nothing with -WhatIf (only reads)' {
        New-ClassroomLab -ConfigPath $cfgPath -WhatIf -InformationAction SilentlyContinue | Out-Null
        ($calls | Where-Object { $_ -match ' create| update| invoke|delete' }) | Should -BeNullOrEmpty
    }
    It 'refuses a deny-listed subscription before anything else' {
        $script:labCtx = [pscustomobject]@{ name = 'Contoso-Production'; id = 'x'; tenantId = 't'; user = @{ name = 'u' } }
        { New-ClassroomLab -ConfigPath $cfgPath -Lab lab01 -AdminPassword $pw -TypedSubscriptionName 'Contoso-Production' -InformationAction SilentlyContinue } | Should -Throw '*deny pattern*'
        ($calls | Where-Object { $_ -match ' create' }) | Should -BeNullOrEmpty
        $script:labCtx = [pscustomobject]@{ name = 'Training Lab Sub'; id = '00000000-0000-0000-0000-000000000001'; tenantId = 't'; user = @{ name = 'instructor@lab.example' } }
    }
    It 'refuses a weak password' {
        $weak = ConvertTo-SecureString 'short' -AsPlainText -Force
        { New-ClassroomLab -ConfigPath $cfgPath -Lab lab01 -AdminPassword $weak -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue } | Should -Throw '*12+ characters*'
    }
    Context 're-run on a DC built before the patch-mode fix (live-run fix)' {
        BeforeEach {
            $script:patched = $false
            Mock -ModuleName ClassroomLabKit Invoke-AzCli -ParameterFilter { ($Arguments -join ' ') -like 'vm boot-diagnostics enable*--name lab01-dc' } {
                $script:calls.Add($Arguments -join ' ')
                if (-not $script:patched) { throw "az vm boot-diagnostics enable failed (exit 1): ERROR: (InvalidParameter) 'PatchMode' must be set to 'AutomaticByPlatform' for resources created with Hotpatch-compatible images." }
            }
            Mock -ModuleName ClassroomLabKit Invoke-AzCli -ParameterFilter { ($Arguments -join ' ') -like 'vm update*' } {
                $script:calls.Add($Arguments -join ' '); $script:patched = $true
            }
            $script:result = New-ClassroomLab -ConfigPath $cfgPath -Lab lab01 -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue 6>$null
        }
        It 'sets patch mode AutomaticByPlatform on that DC only, then turns boot diagnostics on' {
            $upd = @($calls | Where-Object { $_ -like 'vm update*' })
            $upd.Count | Should -Be 1
            $upd[0] | Should -Match '--resource-group rg-claudelab-lab01 --name lab01-dc --set .*patchMode=AutomaticByPlatform'
            @($calls | Where-Object { $_ -like 'vm boot-diagnostics enable*--name lab01-dc' }).Count | Should -Be 2
            $result.Status | Should -Be 'Ready'
        }
    }
    Context 'a full build of lab01 (mocked)' {
        BeforeEach {
            $script:result = New-ClassroomLab -ConfigPath $cfgPath -Lab lab01 -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -InformationAction SilentlyContinue
        }
        It 'reports the lab Ready with the jumpbox public IP' {
            $result.Status | Should -Be 'Ready'
            $result.JumpboxIp | Should -Be '198.51.100.21'
        }
        It 'writes ONLY inside rg-claudelab-lab01' {
            $writes = $calls | Where-Object { $_ -match ' create| update| invoke' -and $_ -notlike 'group create*' }
            $writes | ForEach-Object { $_ | Should -Match '--resource-group rg-claudelab-lab01( |$)' }
        }
        It 'opens RDP to the instructor /32 only, never the internet' {
            $rule = $calls | Where-Object { $_ -like 'network nsg rule create*' }
            $rule | Should -Match '203\.0\.113\.10/32'
            $rule | Should -Not -Match '\*|0\.0\.0\.0/0|Internet'
        }
        It 'never peers, and never sets auto-shutdown' {
            ($calls | Where-Object { $_ -match 'peering|auto-shutdown' }) | Should -BeNullOrEmpty
        }
        It 'gives the DC no public IP and the jumpbox one' {
            ($calls | Where-Object { $_ -like 'network nic create*lab01-dc-nic*' }) | Should -Not -Match 'public-ip'
            ($calls | Where-Object { $_ -like 'network nic create*lab01-jump-nic*' }) | Should -Match '--public-ip-address pip-lab01-jump'
        }
        It 'builds Windows Server 2025 for the DC and the newest Windows 11 Pro for the jumpbox' {
            ($calls | Where-Object { $_ -like 'vm create*lab01-dc *' }) | Should -Match '2025-datacenter'
            ($calls | Where-Object { $_ -like 'vm create*lab01-jump *' }) | Should -Match 'windows-11:win11-25h2-pro'
        }
        It 'uses Azure Hybrid Benefit licensing on both VMs' {
            ($calls | Where-Object { $_ -like 'vm create*lab01-dc *' }) | Should -Match '--license-type Windows_Server'
            ($calls | Where-Object { $_ -like 'vm create*lab01-jump *' }) | Should -Match '--license-type Windows_Client'
        }
        It 'creates the DC with platform-managed patching (hotpatch image)' {
            ($calls | Where-Object { $_ -like 'vm create*lab01-dc *' }) | Should -Match '--patch-mode AutomaticByPlatform'
        }
        It 'turns on boot diagnostics for both VMs' {
            @($calls | Where-Object { $_ -like 'vm boot-diagnostics enable*' }).Count | Should -Be 2
        }
        It 'points the lab VNet DNS at its own DC' {
            ($calls | Where-Object { $_ -like 'network vnet update*' }) | Should -Match '--dns-servers 10\.101\.1\.10'
        }
        It 'runs the guest scripts in order: promote, configure, join, tools' {
            $guestFiles.Count | Should -Be 4
            $guestFiles[0] | Should -Match 'Install-ADDSForest'
            $guestFiles[1] | Should -Match 'Domain Admins'
            $guestFiles[2] | Should -Match 'Add-Computer'
            $guestFiles[3] | Should -Match 'Initialize-MyProfile'
        }
        It 'hands the password to the guest single-quoted, so $$ survives' {
            $guestFiles[0] | Should -Match ([regex]::Escape("`$LabPassword = 'Test`$`$Only`$`$123'"))
        }
        It 'deletes the temporary guest script copies (they held the password)' {
            Get-ChildItem ([System.IO.Path]::GetTempPath()) -Filter 'clab-*.ps1' -ErrorAction SilentlyContinue | Should -BeNullOrEmpty
        }
        It 'tags everything createdBy=ClassroomLabKit' {
            ($calls | Where-Object { $_ -like 'group create*' }) | Should -Match 'createdBy=ClassroomLabKit'
        }
    }
}

Describe 'Add-ClassroomLabAccess' {
    BeforeEach {
        New-Calls
        Mock -ModuleName ClassroomLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            switch -Wildcard ($Arguments -join ' ') {
                'account show*' { return $script:labCtx }
                'group exists*' { return $true }
                'group show*' { return @{ tags = @{ createdBy = 'ClassroomLabKit'; purpose = 'training' } } }
                'network nsg rule list*' { return @(@{ name = 'allow-rdp-instructor'; priority = 100; sourceAddressPrefixes = @('203.0.113.10/32') }) }
            }
        }
    }
    It 'adds a /32 rule at the next free priority' {
        Add-ClassroomLabAccess -ConfigPath $cfgPath -Lab lab03 -IpAddress '198.51.100.44' -InformationAction SilentlyContinue
        $rule = $calls | Where-Object { $_ -like 'network nsg rule create*' }
        $rule | Should -Match 'rg-claudelab-lab03'
        $rule | Should -Match '198\.51\.100\.44/32'
        $rule | Should -Match '--priority 110'
    }
    It 'refuses anything that is not a single public IPv4 address' {
        { Add-ClassroomLabAccess -ConfigPath $cfgPath -Lab lab03 -IpAddress '0.0.0.0/0' } | Should -Throw '*not a public IPv4*'
        { Add-ClassroomLabAccess -ConfigPath $cfgPath -Lab lab03 -IpAddress '10.0.0.4' } | Should -Throw '*not a public IPv4*'
    }
    It 'does nothing when the address is already allowed' {
        Add-ClassroomLabAccess -ConfigPath $cfgPath -Lab lab03 -IpAddress '203.0.113.10' -InformationAction SilentlyContinue
        ($calls | Where-Object { $_ -like 'network nsg rule create*' }) | Should -BeNullOrEmpty
    }
}

Describe 'Set-ClassroomLabInstructorIp' {
    BeforeEach {
        New-Calls
        Mock -ModuleName ClassroomLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            switch -Wildcard ($Arguments -join ' ') {
                'account show*' { return $script:labCtx }
                'group exists*' { return $true }
                'group show*' { return @{ tags = @{ createdBy = 'ClassroomLabKit'; purpose = 'training' } } }
            }
        }
    }
    It 'replaces only the instructor rule, with one /32, in every lab''s own NSG' {
        Set-ClassroomLabInstructorIp -ConfigPath $cfgPath -IpAddress '198.51.100.77' 6>$null
        $upd = @($calls | Where-Object { $_ -like 'network nsg rule update*' })
        $upd.Count | Should -Be 6
        foreach ($n in 0..5) { $upd | Where-Object { $_ -match "rg-claudelab-lab0$n --nsg-name nsg-lab0$n --name allow-rdp-instructor --source-address-prefixes 198\.51\.100\.77/32$" } | Should -Not -BeNullOrEmpty }
        ($calls | Where-Object { $_ -like '*rule create*' -or $_ -like '*delete*' }) | Should -BeNullOrEmpty
    }
    It 'can target one lab' {
        Set-ClassroomLabInstructorIp -ConfigPath $cfgPath -IpAddress '198.51.100.77' -Lab lab00 6>$null
        @($calls | Where-Object { $_ -like 'network nsg rule update*' }).Count | Should -Be 1
    }
    It 'refuses anything that is not a single public IPv4 address' {
        { Set-ClassroomLabInstructorIp -ConfigPath $cfgPath -IpAddress '0.0.0.0/0' } | Should -Throw '*not a public IPv4*'
        { Set-ClassroomLabInstructorIp -ConfigPath $cfgPath -IpAddress '192.168.1.5' } | Should -Throw '*not a public IPv4*'
    }
    It 'changes nothing with -WhatIf' {
        Set-ClassroomLabInstructorIp -ConfigPath $cfgPath -IpAddress '198.51.100.77' -WhatIf 6>$null
        ($calls | Where-Object { $_ -like 'network nsg rule update*' }) | Should -BeNullOrEmpty
    }
}

Describe 'Remove-ClassroomLab' {
    BeforeEach {
        New-Calls
        $script:tags = @{ createdBy = 'ClassroomLabKit'; purpose = 'training' }
        Mock -ModuleName ClassroomLabKit Invoke-AzCli {
            $script:calls.Add($Arguments -join ' ')
            switch -Wildcard ($Arguments -join ' ') {
                'account show*' { return $script:labCtx }
                'group exists*' { return $true }
                'group show*' { return @{ tags = $script:tags } }
                'lock list*' { return @() }
                'network vnet list*' { return @(@{ name = 'vnet-lab'; virtualNetworkPeerings = @() }) }
                'resource list*' { return @(@{ name = 'x' }) }
            }
        }
    }
    It 'deletes all six only after the typed confirmation' {
        Remove-ClassroomLab -ConfigPath $cfgPath -All -TypedConfirmation 'DELETE 6 LABS' -Confirm:$false -InformationAction SilentlyContinue
        @($calls | Where-Object { $_ -like 'group delete*' }).Count | Should -Be 6
    }
    It 'deletes nothing when the confirmation is wrong' {
        { Remove-ClassroomLab -ConfigPath $cfgPath -All -TypedConfirmation 'delete 6 labs' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*does not match*'
        ($calls | Where-Object { $_ -like 'group delete*' }) | Should -BeNullOrEmpty
    }
    It 'refuses a group the kit did not create' {
        $script:tags = @{ createdBy = 'someone-else' }
        { Remove-ClassroomLab -ConfigPath $cfgPath -Lab lab02 -TypedConfirmation 'rg-claudelab-lab02' -Confirm:$false -InformationAction SilentlyContinue } | Should -Throw '*not created by ClassroomLabKit*'
        ($calls | Where-Object { $_ -like 'group delete*' }) | Should -BeNullOrEmpty
    }
}

Describe 'Guest scripts' {
    It '<_> parses' -ForEach (Get-ChildItem (Join-Path (Split-Path $PSScriptRoot -Parent) 'guest') -Filter *.ps1 | ForEach-Object Name) {
        $errs = $null
        [void][System.Management.Automation.Language.Parser]::ParseFile((Join-Path (Split-Path $PSScriptRoot -Parent) "guest\$_"), [ref]$null, [ref]$errs)
        $errs | Should -BeNullOrEmpty
    }
    It 'never leave the password copy behind and never print it' -ForEach @('Initialize-DomainController.ps1', 'Initialize-LabDomain.ps1', 'Join-LabDomain.ps1', 'Install-JumpboxTools.ps1') {
        $t = Get-Content (Join-Path (Split-Path $PSScriptRoot -Parent) "guest\$_") -Raw
        $t | Should -Match 'Remove-Item -LiteralPath \$PSCommandPath'
        $t | Should -Not -Match 'Write-\w+ .*\$LabPassword|"\$LabPassword"'
    }
    It 'puts claude on PATH in every PowerShell window, even one opened before the install (live-run fix)' {
        $t = Get-Content (Join-Path (Split-Path $PSScriptRoot -Parent) 'guest\Install-JumpboxTools.ps1') -Raw
        $t | Should -Match ([regex]::Escape('C:\Program Files\PowerShell\7\profile.ps1'))
        $t | Should -Match ([regex]::Escape('WindowsPowerShell\v1.0\profile.ps1'))
        $t | Should -Match ([regex]::Escape("Join-Path `$HOME '.local\bin'"))
    }
    It 'installs PowerShell from the 7.6 LTS MSI and reads JSON lists the 5.1-safe way (live-run fixes)' {
        $t = Get-Content (Join-Path (Split-Path $PSScriptRoot -Parent) 'guest\Install-JumpboxTools.ps1') -Raw
        $t | Should -Match "tag_name -like 'v7\.6\.\*'"
        $t | Should -Match '\$index = Invoke-RestMethod'
        $t | Should -Not -Match 'Invoke-RestMethod[^\r\n]*\| Where-Object'
    }
}

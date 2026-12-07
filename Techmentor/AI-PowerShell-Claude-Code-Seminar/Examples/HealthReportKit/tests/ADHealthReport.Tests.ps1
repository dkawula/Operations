#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0 unit tests: no domain, no DCs, no Graph needed. Run:  Invoke-Pester .\tests

BeforeAll {
    # Pester can only mock commands that exist. On a Mac or a non-domain laptop, create stubs first.
    foreach ($name in 'Test-WSMan', 'Get-CimInstance', 'Send-MgUserMail') {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value { param($ComputerName, $ClassName, $Filter, $UserId, $BodyParameter) } | Out-Null
        }
    }
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'ADHealthReport\ADHealthReport.psd1') -Force
    $script:configPath = Join-Path $root 'config\HealthReport.psd1'
}

Describe 'Import-HealthConfig' {
    It 'loads the sample config' {
        $cfg = Import-HealthConfig -Path $configPath
        $cfg.Services | Should -Contain 'NTDS'
        $cfg.Mail.Enabled | Should -BeFalse
    }
    It 'throws when Services is missing' {
        $bad = Join-Path $TestDrive 'bad.psd1'
        Set-Content -Path $bad -Value "@{ Report = @{}; Mail = @{ Enabled = `$false } }"
        { Import-HealthConfig -Path $bad } | Should -Throw '*Services*'
    }
    It 'throws when mail is on but From is empty' {
        $bad = Join-Path $TestDrive 'nofrom.psd1'
        Set-Content -Path $bad -Value "@{ Services = @('NTDS'); Report = @{}; Mail = @{ Enabled = `$true; From = '' } }"
        { Import-HealthConfig -Path $bad } | Should -Throw '*Mail.From*'
    }
}

Describe 'Get-DomainControllerList' {
    It 'uses the configured list when there is one' {
        Get-DomainControllerList -Configured 'DC01', 'DC02' | Should -Be @('DC01', 'DC02')
    }
    It 'discovers the forest when the list is empty' {
        Mock -ModuleName ADHealthReport Get-CurrentForest {
            [pscustomobject]@{ Domains = @(
                    [pscustomobject]@{ DomainControllers = @([pscustomobject]@{ Name = 'dc1.lab.local' }, [pscustomobject]@{ Name = 'dc2.lab.local' }) }
                ) }
        }
        Get-DomainControllerList -Configured @() | Should -Be @('dc1.lab.local', 'dc2.lab.local')
    }
}

Describe 'Get-DCServiceState' {
    It 'reports NotFound for a service the DC does not have' {
        Mock -ModuleName ADHealthReport Get-CimInstance {
            @([pscustomobject]@{ Name = 'NTDS'; State = 'Running' })
        }
        $r = Get-DCServiceState -ComputerName DC01 -Service 'NTDS', 'DFSR'
        ($r | Where-Object Service -eq 'NTDS').State | Should -Be 'Running'
        ($r | Where-Object Service -eq 'DFSR').State | Should -Be 'NotFound'
    }
    It 'asks for all services in one CIM call' {
        Mock -ModuleName ADHealthReport Get-CimInstance { @() }
        $null = Get-DCServiceState -ComputerName DC01 -Service 'NTDS', 'DNS', 'W32Time'
        Should -Invoke -ModuleName ADHealthReport Get-CimInstance -Times 1 -Exactly -ParameterFilter {
            $Filter -eq "Name='NTDS' OR Name='DNS' OR Name='W32Time'"
        }
    }
}

Describe 'Get-DCHealth' {
    It 'marks a DC healthy only when every service is Running' {
        Mock -ModuleName ADHealthReport Test-DCReachable { $true }
        Mock -ModuleName ADHealthReport Get-DCServiceState {
            [pscustomobject]@{ ComputerName = 'DC01'; Service = 'NTDS'; State = 'Running' }
            [pscustomobject]@{ ComputerName = 'DC01'; Service = 'DNS'; State = 'Stopped' }
        }
        $r = Get-DCHealth -ComputerName DC01 -Service 'NTDS', 'DNS'
        $r.Healthy | Should -BeFalse
        $r.DNS | Should -Be 'Stopped'
    }
    It 'does not query services on a DC it cannot reach' {
        Mock -ModuleName ADHealthReport Test-DCReachable { $false }
        Mock -ModuleName ADHealthReport Get-DCServiceState { throw 'should not be called' }
        $r = Get-DCHealth -ComputerName DC09 -Service 'NTDS'
        $r.Reachable | Should -BeFalse
        $r.Error | Should -Match 'WinRM'
        Should -Invoke -ModuleName ADHealthReport Get-DCServiceState -Times 0
    }
    It 'keeps going when one DC throws' {
        Mock -ModuleName ADHealthReport Test-DCReachable { $true }
        Mock -ModuleName ADHealthReport Get-DCServiceState { throw 'Access denied' } -ParameterFilter { $ComputerName -eq 'DC01' }
        Mock -ModuleName ADHealthReport Get-DCServiceState { [pscustomobject]@{ ComputerName = 'DC02'; Service = 'NTDS'; State = 'Running' } } -ParameterFilter { $ComputerName -eq 'DC02' }
        $r = Get-DCHealth -ComputerName DC01, DC02 -Service 'NTDS' -WarningAction SilentlyContinue
        $r.Count | Should -Be 2
        $r[0].Error | Should -Be 'Access denied'
        $r[1].Healthy | Should -BeTrue
    }
}

Describe 'ConvertTo-HealthReportHtml' {
    It 'summarises how many DCs need attention and flags bad cells' {
        $rows = @(
            [pscustomobject]@{ ComputerName = 'DC01'; Reachable = $true; Healthy = $true; NTDS = 'Running'; Error = $null }
            [pscustomobject]@{ ComputerName = 'DC02'; Reachable = $true; Healthy = $false; NTDS = 'Stopped'; Error = $null }
        )
        $html = $rows | ConvertTo-HealthReportHtml -Title 'Test <Report>'
        $html | Should -Match '1 of 2 domain controllers need attention'
        $html | Should -Match '<td class="bad">Stopped</td>'
        $html | Should -Match 'Test &lt;Report&gt;'
    }
}

Describe 'Send-HealthReport' {
    It 'sends nothing with -WhatIf' {
        Mock -ModuleName ADHealthReport Send-MgUserMail { }
        Send-HealthReport -From 'a@contoso.example' -To 'b@contoso.example' -Subject 's' -Html '<p>x</p>' -WhatIf
        Should -Invoke -ModuleName ADHealthReport Send-MgUserMail -Times 0
    }
    It 'builds one recipient per address' {
        Mock -ModuleName ADHealthReport Send-MgUserMail { }
        Send-HealthReport -From 'a@contoso.example' -To 'b@contoso.example', 'c@contoso.example' -Subject 's' -Html '<p>x</p>' -Confirm:$false
        Should -Invoke -ModuleName ADHealthReport Send-MgUserMail -Times 1 -ParameterFilter {
            $UserId -eq 'a@contoso.example' -and $BodyParameter.Message.ToRecipients.Count -eq 2
        }
    }
}

Describe 'Invoke-ADHealthReport' {
    It 'writes no file and sends no mail with -WhatIf' {
        $cfgFile = Join-Path $TestDrive 'cfg.psd1'
        $out = Join-Path $TestDrive 'out'
        Set-Content -Path $cfgFile -Value "@{ DomainControllers = @('DC01'); Services = @('NTDS'); Report = @{ Title = 'T'; OutputPath = '$out' }; Mail = @{ Enabled = `$false } }"
        Mock -ModuleName ADHealthReport Get-DCHealth { [pscustomobject]@{ ComputerName = 'DC01'; Reachable = $true; Healthy = $true; NTDS = 'Running'; Error = $null } }
        $null = Invoke-ADHealthReport -ConfigPath $cfgFile -WhatIf
        Test-Path $out | Should -BeFalse
    }
}

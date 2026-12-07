#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0: unit tests. Run anywhere, no Hyper-V needed:  Invoke-Pester .\tests\DemoLabKit.Tests.ps1

BeforeAll {
    # Pester can only mock commands that exist. On a laptop without Hyper-V, create stubs first.
    foreach ($name in 'Stop-VM', 'Start-VM') {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value { param([string]$Name, [switch]$Force) } | Out-Null
        }
    }
    $repoRoot = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $repoRoot 'DemoLabKit\DemoLabKit.psd1') -Force
    $script:cred = [pscredential]::new('Administrator', (ConvertTo-SecureString 'Workshop-Only-123!' -AsPlainText -Force))
}

Describe 'Import-LabConfig' {
    It 'loads the sample config' {
        $cfg = Import-LabConfig -Path (Join-Path (Split-Path $PSScriptRoot -Parent) 'config\LabConfig.psd1')
        $cfg.Domain.Name | Should -Be 'lab.local'
    }
    It 'throws when a required key is missing' {
        $bad = Join-Path $TestDrive 'bad.psd1'
        Set-Content -Path $bad -Value "@{ Lab = @{ WorkingDir = 'C:\x' } }"
        { Import-LabConfig -Path $bad } | Should -Throw '*missing required setting*'
    }
    It 'rejects a WorkingDir that ends in a backslash' {
        $bad = Join-Path $TestDrive 'slash.psd1'
        Set-Content -Path $bad -Value @'
@{ Lab = @{ WorkingDir='C:\x\'; Organization='o'; Owner='o'; TimeZone='UTC' }
   Domain = @{ Name='lab.local' }; Network = @{ SwitchName='s'; Subnet='10.0.0.' } }
'@
        { Import-LabConfig -Path $bad } | Should -Throw '*backslash*'
    }
}

Describe 'Confirm-LabPath' {
    It 'creates a missing folder' {
        $p = Join-Path $TestDrive 'new\folder'
        Confirm-LabPath -Path $p | Out-Null
        Test-Path $p | Should -BeTrue
    }
    It 'changes nothing with -WhatIf' {
        $p = Join-Path $TestDrive 'whatif'
        Confirm-LabPath -Path $p -WhatIf
        Test-Path $p | Should -BeFalse
    }
    It 'is safe to run twice' {
        $p = Join-Path $TestDrive 'twice'
        Confirm-LabPath -Path $p | Out-Null
        { Confirm-LabPath -Path $p } | Should -Not -Throw
    }
}

Describe 'New-LabUnattendFile' {
    BeforeAll {
        $script:file = Join-Path $TestDrive 'unattend.xml'
        New-LabUnattendFile -Path $file -ComputerName 'LAB-DC1' -Organization 'Workshop Lab' -Owner 'Lab Admin' -TimeZone 'UTC' -AdminCredential $cred | Out-Null
        $script:xml = [xml](Get-Content $file -Raw)
        $ns = @{ u = 'urn:schemas-microsoft-com:unattend' }
        $script:spec = (Select-Xml -Xml $xml -XPath "//u:settings[@pass='specialize']/u:component" -Namespace $ns).Node
        $script:oobe = (Select-Xml -Xml $xml -XPath "//u:settings[@pass='oobeSystem']/u:component" -Namespace $ns).Node
    }
    It 'uses the Organization parameter (the original hardcoded it)' { $spec.RegisteredOrganization | Should -Be 'Workshop Lab' }
    It 'uses the Owner parameter (the original hardcoded it)'        { $spec.RegisteredOwner | Should -Be 'Lab Admin' }
    It 'sets the computer name'                                      { $spec.ComputerName | Should -Be 'LAB-DC1' }
    It 'never writes the password in plain text' {
        (Get-Content $file -Raw) | Should -Not -Match 'Workshop-Only-123!'
        $oobe.UserAccounts.AdministratorPassword.PlainText | Should -Be 'false'
    }
    It 'encodes the password the way Setup reads it' {
        $decoded = [Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($oobe.UserAccounts.AdministratorPassword.Value))
        $decoded | Should -Be 'Workshop-Only-123!AdministratorPassword'
    }
    It 'adds no ProductKey unless asked' { $spec.ProductKey | Should -BeNullOrEmpty }
    It 'writes nothing with -WhatIf' {
        $p = Join-Path $TestDrive 'whatif.xml'
        New-LabUnattendFile -Path $p -Organization o -Owner o -TimeZone UTC -AdminCredential $cred -WhatIf
        Test-Path $p | Should -BeFalse
    }
}

Describe 'Wait-LabVMReady' {
    It 'returns once the VM answers' {
        Mock -ModuleName DemoLabKit Invoke-Command { 'ready' }
        { Wait-LabVMReady -VMName LAB-DC1 -Credential $cred -TimeoutSeconds 10 -PollSeconds 1 } | Should -Not -Throw
        Should -Invoke -ModuleName DemoLabKit Invoke-Command -Times 1 -Exactly
    }
    It 'times out instead of looping forever (the original never stopped)' {
        Mock -ModuleName DemoLabKit Invoke-Command { throw 'not up' }
        # Real clock, short sleeps: the test takes about 5 seconds.
        Mock -ModuleName DemoLabKit Start-Sleep { [System.Threading.Thread]::Sleep(500) }
        { Wait-LabVMReady -VMName LAB-DC1 -Credential $cred -TimeoutSeconds 5 -PollSeconds 1 } | Should -Throw '*did not answer*'
    }
}

Describe 'Restart-LabVM' {
    BeforeEach {
        Mock -ModuleName DemoLabKit Stop-VM { }
        Mock -ModuleName DemoLabKit Start-VM { }
    }
    It 'refuses a VM outside the lab prefix' {
        { Restart-LabVM -VMName 'PROD-SQL01' -Prefix 'LAB-' } | Should -Throw '*Refusing*'
        Should -Invoke -ModuleName DemoLabKit Stop-VM -Times 0 -Exactly
    }
    It 'stops and starts a lab VM' {
        Restart-LabVM -VMName 'LAB-DC1' -Prefix 'LAB-' -Confirm:$false
        Should -Invoke -ModuleName DemoLabKit Stop-VM -Times 1 -Exactly
        Should -Invoke -ModuleName DemoLabKit Start-VM -Times 1 -Exactly
    }
    It 'does nothing with -WhatIf' {
        Restart-LabVM -VMName 'LAB-DC1' -Prefix 'LAB-' -WhatIf
        Should -Invoke -ModuleName DemoLabKit Stop-VM -Times 0 -Exactly
    }
}

#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0 unit tests: no tenant, no Graph modules needed. Run:  Invoke-Pester .\tests

BeforeAll {
    $stubs = 'Connect-MgGraph', 'Get-MgContext', 'Get-MgUserManagedDevice', 'Get-MgDeviceManagementManagedDevice',
             'Sync-MgDeviceManagementManagedDevice', 'Lock-MgDeviceManagementManagedDeviceRemote',
             'Invoke-MgRetireDeviceManagementManagedDevice', 'Clear-MgDeviceManagementManagedDevice'
    foreach ($name in $stubs) {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value { param($UserId, $ManagedDeviceId, $Filter, $BodyParameter, $Scopes, $ClientId, $TenantId, $CertificateThumbprint, $ErrorAction, [switch]$All, [switch]$NoWelcome) } | Out-Null
        }
    }
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'IntuneDeviceKit\IntuneDeviceKit.psd1') -Force
}

Describe 'Least-privilege scopes' {
    It 'asks for read scopes only by default' {
        InModuleScope IntuneDeviceKit { Get-IntuneScope } | Should -Not -Contain 'DeviceManagementManagedDevices.PrivilegedOperations.All'
    }
    It 'adds PrivilegedOperations only in Act mode' {
        InModuleScope IntuneDeviceKit { Get-IntuneScope -Mode Act } | Should -Contain 'DeviceManagementManagedDevices.PrivilegedOperations.All'
    }
    It 'never asks for ReadWrite.All' {
        InModuleScope IntuneDeviceKit { Get-IntuneScope -Mode Act } | Should -Not -Contain 'DeviceManagementManagedDevices.ReadWrite.All'
    }
}

Describe 'Connect-IntuneKit' {
    It 'signs in through your own Lab 4 app with read scopes when given -ClientId and -TenantId' {
        Mock -ModuleName IntuneDeviceKit Connect-MgGraph { }
        Mock -ModuleName IntuneDeviceKit Get-MgContext { [pscustomobject]@{ TenantId = 't'; Account = 'a'; AuthType = 'Delegated'; Scopes = @() } }
        $null = Connect-IntuneKit -ClientId 'app-id' -TenantId 'tenant-id' -InformationAction SilentlyContinue
        Should -Invoke -ModuleName IntuneDeviceKit Connect-MgGraph -Times 1 -ParameterFilter {
            $ClientId -eq 'app-id' -and $TenantId -eq 'tenant-id' -and $Scopes -contains 'DeviceManagementManagedDevices.Read.All' -and -not $CertificateThumbprint }
    }
}

Describe 'Get-UserManagedDevice' {
    BeforeAll {
        Mock -ModuleName IntuneDeviceKit Get-MgUserManagedDevice {
            [pscustomobject]@{ Id = '1'; DeviceName = 'LAPTOP-0001'; OperatingSystem = 'Windows'; ComplianceState = 'compliant'; LastSyncDateTime = (Get-Date) }
            [pscustomobject]@{ Id = '2'; DeviceName = 'LAPTOP-0042'; OperatingSystem = 'Windows'; ComplianceState = 'noncompliant'; LastSyncDateTime = (Get-Date) }
        }
    }
    It 'returns every device without a filter' {
        @(Get-UserManagedDevice -UserPrincipalName 'alex@contoso.example').Count | Should -Be 2
    }
    It 'filters by device name instead of a hardcoded name' {
        $d = Get-UserManagedDevice -UserPrincipalName 'alex@contoso.example' -DeviceName 'LAPTOP-0042'
        $d.Id | Should -Be '2'
        $d.User | Should -Be 'alex@contoso.example'
    }
}

Describe 'Get-StaleManagedDevice' {
    It 'sends a server-side lastSyncDateTime filter in UTC' {
        Mock -ModuleName IntuneDeviceKit Get-MgDeviceManagementManagedDevice { }
        $now = [datetime]::SpecifyKind([datetime]'2026-12-10T15:00:00', 'Utc')
        Get-StaleManagedDevice -Days 30 -Now $now
        Should -Invoke -ModuleName IntuneDeviceKit Get-MgDeviceManagementManagedDevice -Times 1 -ParameterFilter {
            $Filter -eq 'lastSyncDateTime le 2026-11-10T15:00:00Z'
        }
    }
}

Describe 'Invoke-ManagedDeviceAction' {
    BeforeEach {
        foreach ($c in 'Sync-MgDeviceManagementManagedDevice', 'Lock-MgDeviceManagementManagedDeviceRemote', 'Invoke-MgRetireDeviceManagementManagedDevice', 'Clear-MgDeviceManagementManagedDevice') {
            Mock -ModuleName IntuneDeviceKit $c { }
        }
    }
    It 'sends nothing with -WhatIf, even for Wipe' {
        Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'LAPTOP-0042' -Action Wipe -WhatIf
        Should -Invoke -ModuleName IntuneDeviceKit Clear-MgDeviceManagementManagedDevice -Times 0
    }
    It 'syncs without a typed confirmation' {
        $r = Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'LAPTOP-0042' -Action Sync -Confirm:$false
        $r.Action | Should -Be 'Sync'
        Should -Invoke -ModuleName IntuneDeviceKit Sync-MgDeviceManagementManagedDevice -Times 1 -ParameterFilter { $ManagedDeviceId -eq '2' }
    }
    It 'refuses a wipe when the typed name does not match' {
        { Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'LAPTOP-0042' -Action Wipe -ConfirmDeviceName 'LAPTOP-0041' -Confirm:$false } | Should -Throw '*cancelled*'
        Should -Invoke -ModuleName IntuneDeviceKit Clear-MgDeviceManagementManagedDevice -Times 0
    }
    It 'typed confirmation is case-sensitive' {
        { Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'LAPTOP-0042' -Action Retire -ConfirmDeviceName 'laptop-0042' -Confirm:$false } | Should -Throw
    }
    It 'retires when the typed name matches' {
        Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'LAPTOP-0042' -Action Retire -ConfirmDeviceName 'LAPTOP-0042' -Confirm:$false | Out-Null
        Should -Invoke -ModuleName IntuneDeviceKit Invoke-MgRetireDeviceManagementManagedDevice -Times 1
    }
    It 'rejects an unknown action' {
        { Invoke-ManagedDeviceAction -DeviceId '2' -DeviceName 'X' -Action Delete -Confirm:$false } | Should -Throw
    }
}

Describe 'Export-ManagedDeviceReport' {
    It 'writes CSV with one row per device' {
        $p = Join-Path $TestDrive 'r.csv'
        @([pscustomobject]@{ DeviceName = 'A' }, [pscustomobject]@{ DeviceName = 'B' }) | Export-ManagedDeviceReport -Path $p | Out-Null
        @(Import-Csv $p).Count | Should -Be 2
    }
    It 'writes nothing with -WhatIf' {
        $p = Join-Path $TestDrive 'w.csv'
        [pscustomobject]@{ DeviceName = 'A' } | Export-ManagedDeviceReport -Path $p -WhatIf | Out-Null
        Test-Path $p | Should -BeFalse
    }
}

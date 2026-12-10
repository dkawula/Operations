#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Ring 0 unit tests: no AD needed. Run:  Invoke-Pester .\tests

BeforeAll {
    foreach ($name in 'Get-ADComputer', 'Disable-ADAccount', 'Enable-ADAccount', 'Set-ADComputer') {
        if (-not (Get-Command -Name $name -ErrorAction SilentlyContinue)) {
            New-Item -Path "function:global:$name" -Value { param($Identity, $Filter, $SearchBase, $Properties, $Description) } | Out-Null
        }
    }
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'RunbookKit\RunbookKit.psd1') -Force
    $script:runbook = Join-Path $root 'runbooks\Disable-StaleComputers.psd1'

    function script:New-TestPlan {
        param([int]$Count = 3, [string]$As = 'LAB\alice')
        $global:RBK_Operator = $As
        $global:RBK_Count = $Count
        Mock -ModuleName RunbookKit Get-CurrentOperator { $global:RBK_Operator }
        Mock -ModuleName RunbookKit Get-ADComputer {
            1..$global:RBK_Count | ForEach-Object { [pscustomobject]@{ DistinguishedName = "CN=PC$_,OU=Workstations,DC=lab,DC=local"; Name = "PC$_"; LastLogonDate = (Get-Date).AddDays(-200) } }
        }
        New-RunbookPlan -RunbookPath $runbook -OutputPath (Join-Path $TestDrive 'plans') -InformationAction SilentlyContinue
    }
    function script:Approve-As {
        param([string]$Path, [string]$As = 'LAB\bob')
        $global:RBK_Operator = $As
        Mock -ModuleName RunbookKit Get-CurrentOperator { $global:RBK_Operator }
        Approve-RunbookPlan -PlanPath $Path -Confirm:$false
    }
}

AfterAll { Remove-Variable -Name RBK_Operator, RBK_Count -Scope Global -ErrorAction SilentlyContinue }

Describe 'New-RunbookPlan (read-only)' {
    It 'writes a plan with every target and a hash' {
        $file = New-TestPlan -Count 3
        $plan = Get-RunbookPlan -PlanPath $file.FullName
        @($plan.Targets).Count | Should -Be 3
        $plan.Hash | Should -Match '^[0-9a-f]{64}$'
        $plan.ApprovedBy | Should -BeNullOrEmpty
    }
    It 'changes nothing in AD while planning' {
        Mock -ModuleName RunbookKit Disable-ADAccount { }
        $null = New-TestPlan -Count 2
        Should -Invoke -ModuleName RunbookKit Disable-ADAccount -Times 0
    }
    It 'keeps the same hash after the plan is saved and read back (regression: JSON date round-trip)' {
        1..15 | ForEach-Object {
            $file = New-TestPlan -Count 1
            $plan = Get-RunbookPlan -PlanPath $file.FullName
            InModuleScope RunbookKit -Parameters @{ P = $plan } { param($P) Get-PlanHash -Plan $P } | Should -Be $plan.Hash
        }
    }
    It 'shows the targets and writes no plan file with -WhatIf' {
        $global:RBK_Operator = 'LAB\alice'; $global:RBK_Count = 2
        Mock -ModuleName RunbookKit Get-CurrentOperator { $global:RBK_Operator }
        Mock -ModuleName RunbookKit Get-ADComputer {
            1..$global:RBK_Count | ForEach-Object { [pscustomobject]@{ DistinguishedName = "CN=PC$_,OU=Workstations,DC=lab,DC=local"; Name = "PC$_"; LastLogonDate = (Get-Date).AddDays(-200) } }
        }
        $out = Join-Path $TestDrive 'whatif-plans'
        $plan = New-RunbookPlan -RunbookPath $runbook -OutputPath $out -WhatIf -InformationAction SilentlyContinue
        @($plan.Targets).Name | Should -Be @('PC1', 'PC2')
        Test-Path $out | Should -BeFalse
    }
    It 'refuses a plan bigger than MaxTargets (blast radius)' {
        { New-TestPlan -Count 26 } | Should -Throw '*at most 25*'
    }
}

Describe 'StaleComputer handler (discovery rules)' {
    BeforeAll {
        Mock -ModuleName RunbookKit Get-ADComputer {
            [pscustomobject]@{ DistinguishedName = 'CN=OLD,OU=Workstations,DC=lab,DC=local'; Name = 'OLD'; LastLogonDate = (Get-Date).AddDays(-200) }
            [pscustomobject]@{ DistinguishedName = 'CN=NEW,OU=Workstations,DC=lab,DC=local'; Name = 'NEW'; LastLogonDate = (Get-Date).AddDays(-3) }
            [pscustomobject]@{ DistinguishedName = 'CN=NEVER,OU=Workstations,DC=lab,DC=local'; Name = 'NEVER'; LastLogonDate = $null }
        }
    }
    It 'finds old logons and never-signed-in accounts when IncludeNeverSignedIn is on (the lab)' {
        $t = InModuleScope RunbookKit { Get-StaleComputerTarget -Parameters @{ InactiveDays = 90; SearchBase = 'OU=x'; IncludeNeverSignedIn = $true } }
        @($t).Name | Should -Be @('OLD', 'NEVER')
        ($t | Where-Object Name -eq 'NEVER').Detail | Should -Be 'Never signed in'
    }
    It 'skips never-signed-in accounts when IncludeNeverSignedIn is off, and never takes a recent logon' {
        $t = InModuleScope RunbookKit { Get-StaleComputerTarget -Parameters @{ InactiveDays = 90; SearchBase = 'OU=x' } }
        @($t).Name | Should -Be @('OLD')
    }
    It 'the lab runbook counts never-signed-in computers as stale' {
        (Import-PowerShellDataFile $runbook).Parameters.IncludeNeverSignedIn | Should -BeTrue
    }
}

Describe 'Approve-RunbookPlan' {
    It 'enforces the two-person rule' {
        $file = New-TestPlan -As 'LAB\alice'
        { Approve-As -Path $file.FullName -As 'LAB\alice' } | Should -Throw '*Two-person*'
    }
    It 'records approver and hash when someone else approves' {
        $file = New-TestPlan -As 'LAB\alice'
        $null = Approve-As -Path $file.FullName -As 'LAB\bob'
        $plan = Get-RunbookPlan -PlanPath $file.FullName
        $plan.ApprovedBy | Should -Be 'LAB\bob'
        $plan.ApprovedHash | Should -Be $plan.Hash
    }
    It 'refuses a plan that was edited after it was made' {
        $file = New-TestPlan
        (Get-Content $file.FullName -Raw) -replace 'PC1', 'DC01' | Set-Content $file.FullName
        { Approve-As -Path $file.FullName } | Should -Throw '*changed*'
    }
}

Describe 'Invoke-RunbookPlan guardrails' {
    BeforeEach {
        Mock -ModuleName RunbookKit Disable-ADAccount { }
        Mock -ModuleName RunbookKit Set-ADComputer { }
        $script:logs = Join-Path $TestDrive ('logs-' + [guid]::NewGuid())
    }
    It 'refuses an unapproved plan' {
        $file = New-TestPlan
        { Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs } | Should -Throw '*not approved*'
        Should -Invoke -ModuleName RunbookKit Disable-ADAccount -Times 0
    }
    It 'refuses a plan whose targets were swapped after approval' {
        $file = New-TestPlan
        $null = Approve-As -Path $file.FullName
        (Get-Content $file.FullName -Raw) -replace 'CN=PC2', 'CN=DC01' | Set-Content $file.FullName
        { Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs } | Should -Throw '*changed after approval*'
    }
    It 'refuses an expired approval' {
        $file = New-TestPlan
        $null = Approve-As -Path $file.FullName
        { Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs -Now (Get-Date).AddHours(30) } | Should -Throw '*expired*'
    }
    It 'applies nothing with -WhatIf but still logs the run' {
        $file = New-TestPlan -Count 2
        $null = Approve-As -Path $file.FullName
        $log = Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs -WhatIf
        Should -Invoke -ModuleName RunbookKit Disable-ADAccount -Times 0
        @(Get-Content $log.FullName | ConvertFrom-Json | Where-Object Event -eq 'Skipped').Count | Should -Be 2
    }
    It 'applies every target and logs each one' {
        $file = New-TestPlan -Count 3
        $null = Approve-As -Path $file.FullName
        $log = Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs -Confirm:$false
        Should -Invoke -ModuleName RunbookKit Disable-ADAccount -Times 3 -Exactly
        @(Get-Content $log.FullName | ConvertFrom-Json | Where-Object Event -eq 'Applied').Count | Should -Be 3
    }
    It 'stops at the first failure and says how to undo' {
        $file = New-TestPlan -Count 3
        $null = Approve-As -Path $file.FullName
        Mock -ModuleName RunbookKit Disable-ADAccount { throw 'Insufficient access rights' } -ParameterFilter { $Identity -like 'CN=PC2,*' }
        { Invoke-RunbookPlan -PlanPath $file.FullName -LogPath $logs -Confirm:$false } | Should -Throw '*Undo-RunbookRun*'
        Should -Invoke -ModuleName RunbookKit Set-ADComputer -Times 1 -Exactly
    }
}

Describe 'Undo-RunbookRun' {
    It 'reverses only what was applied, newest first' {
        Mock -ModuleName RunbookKit Disable-ADAccount { }
        Mock -ModuleName RunbookKit Set-ADComputer { }
        Mock -ModuleName RunbookKit Enable-ADAccount { }
        $file = New-TestPlan -Count 2
        $null = Approve-As -Path $file.FullName
        $log = Invoke-RunbookPlan -PlanPath $file.FullName -LogPath (Join-Path $TestDrive 'undo') -Confirm:$false
        Undo-RunbookRun -RunLogPath $log.FullName -PlanPath $file.FullName -Confirm:$false
        Should -Invoke -ModuleName RunbookKit Enable-ADAccount -Times 2 -Exactly
        $events = @(Get-Content $log.FullName | ConvertFrom-Json | Where-Object Event -eq 'Undone')
        $events[0].Target | Should -BeLike 'CN=PC2,*'
    }
}

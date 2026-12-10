#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
# Runs the whole WhatIf tour against the fake world and checks that no write got through.

BeforeAll {
    $tour = Join-Path (Split-Path $PSScriptRoot -Parent) 'Invoke-WhatIfTour.ps1'
    $script:out = (& pwsh -NoProfile -File $tour 2>&1 | Out-String) -replace "`e\[[0-9;]*m", ''
}

Describe 'WhatIf tour' {
    It 'finishes' { $out | Should -Match 'Done\. Every' }
    It 'lets no write through to a fake system' { $out | Should -Not -Match 'WRITE-GOT-THROUGH:' }
    It 'shows what each kit would change' {
        foreach ($m in 'Write report', 'Save plan: 3 target\(s\): OLD-PC1', 'Disable stale computer accounts', 'Create lab VNet',
            'DELETE resource group and everything in it', 'Wipe', 'Create app registration', 'Restart VM', 'Grant Azure role', 'Enable litigation hold', 'Write evidence pack') {
            $out | Should -Match $m
        }
    }
    It 'shows every guardrail refusing' {
        foreach ($m in 'Two-person rule', 'not approved', 'only allowed inside the lab resource group', 'does not match',
            'deny pattern', 'not created by AzLabKit', 'lab prefix', 'must start rg- and contain', 'two-person rule', 'never by an AI agent', 'has not been approved') {
            $out | Should -Match $m
        }
    }
}

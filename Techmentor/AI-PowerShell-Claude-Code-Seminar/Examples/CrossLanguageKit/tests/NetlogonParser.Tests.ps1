#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeAll {
    $root = Split-Path -Path $PSScriptRoot -Parent
    Import-Module (Join-Path $root 'powershell\NetlogonParser.psm1') -Force
    $script:fixtures = Join-Path $root 'fixtures'
}

Describe 'ConvertFrom-NetlogonLog' {
    It 'matches the same golden file the Python version is tested against' {
        $got = Get-Content (Join-Path $fixtures 'netlogon.log') | ConvertFrom-NetlogonLog
        $want = Get-Content (Join-Path $fixtures 'expected.json') -Raw | ConvertFrom-Json
        ($got | ConvertTo-Json -Depth 5 -Compress) | Should -Be ($want | ConvertTo-Json -Depth 5 -Compress)
    }
    It 'sorts IPs numerically, not alphabetically' {
        $got = '12/07 08:00:00 [1] D: NO_CLIENT_SITE: B 10.0.0.10', '12/07 08:00:00 [1] D: NO_CLIENT_SITE: A 10.0.0.9' | ConvertFrom-NetlogonLog
        $got.missing.ip | Should -Be @('10.0.0.9', '10.0.0.10')
    }
    It 'copes with Windows line endings' {
        $got = "12/07 08:00:00 [1] D: NO_CLIENT_SITE: A 10.0.0.9`r" | ConvertFrom-NetlogonLog
        $got.missing[0].ip | Should -Be '10.0.0.9'
    }
}

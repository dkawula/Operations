BeforeAll { . $PSScriptRoot/Get-DiskStatus.ps1 }

Describe 'Get-DiskStatus' {
    Context 'percentage thresholds' {
        It 'is <Expected> at <Pct>% free' -ForEach @(
            @{ Pct = 5;  Expected = 'Critical' }
            @{ Pct = 15; Expected = 'Warning' }
            @{ Pct = 50; Expected = 'OK' }
        ) {
            Get-DiskStatus -FreeBytes ($Pct * 1GB) -SizeBytes 100GB |
                Should -Be $Expected
        }
    }
}

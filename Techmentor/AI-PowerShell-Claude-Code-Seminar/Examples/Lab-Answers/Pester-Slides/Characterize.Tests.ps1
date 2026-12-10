BeforeDiscovery {
    # The old script: next to this file (as on the slide), or in the Operations repo.
    $script:src = @("$PSScriptRoot/Weekly-Health-Report.ps1", "$HOME/Seminar/Operations/Active Directory/Weekly-Health-Report.ps1") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
}
BeforeAll {
    $src = @("$PSScriptRoot/Weekly-Health-Report.ps1", "$HOME/Seminar/Operations/Active Directory/Weekly-Health-Report.ps1") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if (-not $src) { return }
    # Load ONE function from the old script. Never run the script.
    $ast = [System.Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
    $fn = $ast.Find({ $args[0].Name -eq 'Getservicestatus' }, $true)
    . ([scriptblock]::Create($fn.Extent.Text))
    # Stub: on PowerShell 7, Get-Service has no -ComputerName
    function Get-Service { param($ComputerName) }
}
Describe 'Getservicestatus, as it behaves today' -Skip:(-not $src) {
    It 'returns the status of a service that exists' {
        Mock Get-Service { [pscustomobject]@{ Name = 'NTDS'; Status = 'Running' } }
        Getservicestatus -service NTDS -server DC01 | Should -Be 'Running'
    }
    It 'returns "Not found" when the DC has no such service' {
        Mock Get-Service { }
        Getservicestatus -service DFSR -server DC01 |
            Should -Be 'Not found'
    }
}

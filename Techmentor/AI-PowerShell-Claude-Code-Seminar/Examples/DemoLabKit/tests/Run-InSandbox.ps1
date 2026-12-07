<#
.SYNOPSIS
Runs INSIDE Windows Sandbox. Executes the integration tests and writes results to C:\Out.
.NOTES
Windows Sandbox has no network here, so Pester must come from the repo: run
tests\Save-TestDependencies.ps1 once on the host first (it saves Pester to tests\deps).
#>
$ErrorActionPreference = 'Stop'
$out = 'C:\Out'
Start-Transcript -Path (Join-Path $out 'transcript.txt') -Force | Out-Null
try {
    $deps = 'C:\Repo\tests\deps'
    $env:PSModulePath = "$deps;$env:PSModulePath"
    Import-Module Pester -MinimumVersion 5.0 -ErrorAction Stop

    $config = New-PesterConfiguration
    $config.Run.Path = 'C:\Repo\tests\Integration'
    $config.Run.PassThru = $true
    $config.TestResult.Enabled = $true
    $config.TestResult.OutputFormat = 'NUnitXml'
    $config.TestResult.OutputPath = Join-Path $out 'results.xml'
    $config.Output.Verbosity = 'Detailed'

    $result = Invoke-Pester -Configuration $config

    $summary = [ordered]@{
        Computer = $env:COMPUTERNAME
        Ran      = (Get-Date).ToString('s')
        Passed   = $result.PassedCount
        Failed   = $result.FailedCount
        Skipped  = $result.SkippedCount
        Tests    = @($result.Tests | ForEach-Object { [ordered]@{ Name = $_.ExpandedPath; Result = $_.Result } })
    }
    $summary | ConvertTo-Json -Depth 4 | Set-Content -Path (Join-Path $out 'summary.json') -Encoding UTF8
}
catch {
    @{ Error = $_.Exception.Message } | ConvertTo-Json | Set-Content -Path (Join-Path $out 'summary.json') -Encoding UTF8
}
finally {
    Stop-Transcript | Out-Null
    Set-Content -Path (Join-Path $out 'done.txt') -Value (Get-Date).ToString('s')
}

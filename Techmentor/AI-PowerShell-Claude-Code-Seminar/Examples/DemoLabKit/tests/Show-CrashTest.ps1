<#
.SYNOPSIS
M11 "Crash test" demo: run the unit tests green, break Restart-LabVM on purpose, watch a test go red, put it back.

.DESCRIPTION
Works on a throwaway copy of the module in a temp folder, so the real code is never touched.
  1. Copies DemoLabKit and its tests to a temp folder.
  2. Runs Pester: everything should pass.
  3. Removes the lab-prefix guard from Restart-LabVM in the copy (the "airbag").
  4. Runs Pester again: 'refuses a VM outside the lab prefix' goes red.
  5. Deletes the temp copy.

.EXAMPLE
.\tests\Show-CrashTest.ps1
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent $PSScriptRoot
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("crashtest-" + [guid]::NewGuid().ToString('N').Substring(0, 8))

if (-not (Get-Module -ListAvailable Pester | Where-Object Version -ge '5.0.0')) {
    throw 'Pester 5 is required: Install-Module Pester -MinimumVersion 5.6.1 -Scope CurrentUser'
}
Import-Module Pester -MinimumVersion 5.0.0

function Invoke-Run([string]$Title) {
    Write-Host ""
    Write-Host "=== $Title ===" -ForegroundColor Cyan
    $cfg = New-PesterConfiguration
    $cfg.Run.Path = Join-Path $work 'tests\DemoLabKit.Tests.ps1'
    $cfg.Run.PassThru = $true
    $cfg.Output.Verbosity = 'Detailed'
    $r = Invoke-Pester -Configuration $cfg
    $colour = if ($r.FailedCount -eq 0) { 'Green' } else { 'Red' }
    Write-Host ("Passed: {0}  Failed: {1}" -f $r.PassedCount, $r.FailedCount) -ForegroundColor $colour
    $r
}

try {
    New-Item -ItemType Directory -Path $work | Out-Null
    foreach ($item in 'DemoLabKit', 'config', 'tests') {
        Copy-Item -Path (Join-Path $repo $item) -Destination $work -Recurse
    }

    $first = Invoke-Run 'Run 1: the car as built'

    $target = Join-Path $work 'DemoLabKit\Public\Restart-LabVM.ps1'
    $code = Get-Content -Path $target -Raw
    $guard = '(?s)\s*if \(-not \$VMName\.StartsWith\(\$Prefix.*?\r?\n\s*\}\r?\n'
    $broken = [regex]::Replace($code, $guard, "`n", 1)
    if ($broken -eq $code) { throw 'Could not find the prefix guard in Restart-LabVM.ps1; has it been renamed?' }
    Set-Content -Path $target -Value $broken -Encoding utf8
    Write-Host ""
    Write-Host 'Removed the lab-prefix guard from Restart-LabVM (in the temp copy only).' -ForegroundColor Yellow

    $second = Invoke-Run 'Run 2: airbag removed'

    Write-Host ""
    if ($first.FailedCount -eq 0 -and $second.FailedCount -gt 0) {
        Write-Host 'Crash test worked: the tests caught the missing guard.' -ForegroundColor Green
        $second.Failed | ForEach-Object { Write-Host ("  RED: {0}" -f $_.ExpandedPath) -ForegroundColor Red }
    }
    elseif ($first.FailedCount -gt 0) {
        Write-Host 'Run 1 was not green. Fix the code first, then run the demo.' -ForegroundColor Red
    }
    else {
        Write-Host 'No test caught the missing guard. That is the lesson: write the test that would.' -ForegroundColor Red
    }
}
finally {
    if (Test-Path $work) { Remove-Item -Path $work -Recurse -Force }
}

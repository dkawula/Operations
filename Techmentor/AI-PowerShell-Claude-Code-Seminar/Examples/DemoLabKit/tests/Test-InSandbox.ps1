<#
.SYNOPSIS
Run on the HOST. Stand up a Windows Sandbox, run the integration tests in it, read the
results, and report PASS/FAIL. The sandbox is thrown away afterwards.
.DESCRIPTION
Ring 1 of the workshop's test-environment model (M12):
  stand up -> run -> validate -> tear down -> roll up.
Exits 1 if any test failed, so CI or a pre-push hook can use it.
.EXAMPLE
.\tests\Test-InSandbox.ps1
#>
[CmdletBinding()]
param(
    [ValidateRange(60, 3600)][int]$TimeoutSeconds = 600
)
$ErrorActionPreference = 'Stop'
$repo = Split-Path -Path $PSScriptRoot -Parent
$out  = Join-Path $PSScriptRoot 'out'

# Prerequisites
if (-not (Get-Command WindowsSandbox.exe -ErrorAction SilentlyContinue)) {
    throw 'Windows Sandbox is not enabled. Run (as admin): Enable-WindowsOptionalFeature -Online -FeatureName Containers-DisposableClientVM -All   then restart.'
}
if (-not (Test-Path (Join-Path $PSScriptRoot 'deps\Pester'))) {
    throw 'Pester is not staged for the offline sandbox. Run .\tests\Save-TestDependencies.ps1 first.'
}

# Fresh output folder every run
if (Test-Path $out) { Remove-Item -Path $out -Recurse -Force }
New-Item -Path $out -ItemType Directory | Out-Null

# Write a .wsb with this machine's real paths
$wsb = Join-Path $env:TEMP 'DemoLabKit-Test.wsb'
(Get-Content (Join-Path $PSScriptRoot 'Sandbox.wsb') -Raw).
    Replace('C:\Workshop\DemoLabKit\tests\out', $out).
    Replace('C:\Workshop\DemoLabKit', $repo) | Set-Content -Path $wsb -Encoding UTF8

# Stand up
Write-Host "Starting Windows Sandbox (repo mapped read-only, results -> $out)" -ForegroundColor Cyan
Start-Process -FilePath $wsb

# Wait for the run to finish
$deadline = (Get-Date).AddSeconds($TimeoutSeconds)
while (-not (Test-Path (Join-Path $out 'done.txt'))) {
    if ((Get-Date) -gt $deadline) { throw "Sandbox run did not finish within $TimeoutSeconds seconds. See $out\transcript.txt" }
    Start-Sleep -Seconds 5
}

# Tear down: closing the sandbox discards everything inside it
Get-Process -Name 'WindowsSandbox*', 'WindowsSandboxClient', 'WindowsSandboxRemoteSession' -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
Remove-Item $wsb -ErrorAction SilentlyContinue

# Validate
$summary = Get-Content (Join-Path $out 'summary.json') -Raw | ConvertFrom-Json
if ($summary.Error) { throw "Sandbox run failed: $($summary.Error)" }

foreach ($t in $summary.Tests) {
    $color = if ($t.Result -eq 'Passed') { 'Green' } else { 'Red' }
    Write-Host ('{0,-8} {1}' -f $t.Result.ToUpper(), $t.Name) -ForegroundColor $color
}
Write-Host ("Passed {0}  Failed {1}  Skipped {2}  (ran on {3})" -f $summary.Passed, $summary.Failed, $summary.Skipped, $summary.Computer)

if ($summary.Failed -gt 0) { exit 1 }

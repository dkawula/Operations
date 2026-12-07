<#
.SYNOPSIS
Menu front door for DemoLabKit (recipes 8 and 9: echo the command, menu for humans, -Action for machines).
.EXAMPLE
.\Start-DemoLab.ps1                       # interactive menu
.\Start-DemoLab.ps1 -Action Unattend      # same step, no menu
.\Start-DemoLab.ps1 -Action Test
#>
[CmdletBinding()]
param(
    [ValidateSet('Config', 'Folders', 'Unattend', 'Test', 'SandboxTest')]
    [string]$Action,
    [string]$ConfigPath = (Join-Path $PSScriptRoot 'config\LabConfig.psd1')
)
$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'DemoLabKit\DemoLabKit.psd1') -Force

function Show-AndRun {
    # Print the exact command, then run it, so the screen teaches as it goes.
    param([Parameter(Mandatory)][string]$Command)
    Write-Host "  > $Command" -ForegroundColor DarkCyan
    & ([scriptblock]::Create($Command))
}

$steps = [ordered]@{
    Config      = @{ Label = 'Show lab config';                   Run = { Show-AndRun "Import-LabConfig -Path '$ConfigPath' | ConvertTo-Json -Depth 4" } }
    Folders     = @{ Label = 'Create working folders (-WhatIf)';  Run = {
                        $cfg = Import-LabConfig -Path $ConfigPath
                        foreach ($vm in $cfg.VMs) { Show-AndRun "Confirm-LabPath -Path '$($cfg.Lab.WorkingDir)\$($vm.Name)' -WhatIf" } } }
    Unattend    = @{ Label = 'Write unattend.xml for every VM';   Run = {
                        $cfg  = Import-LabConfig -Path $ConfigPath
                        $cred = Get-Credential -UserName Administrator -Message 'Local admin password for the lab VMs'
                        foreach ($vm in $cfg.VMs) {
                            $path = Join-Path $cfg.Lab.WorkingDir "$($vm.Name)\unattend.xml"
                            Write-Host "  > New-LabUnattendFile -Path '$path' -ComputerName $($vm.Name) ..." -ForegroundColor DarkCyan
                            New-LabUnattendFile -Path $path -ComputerName $vm.Name -Organization $cfg.Lab.Organization `
                                -Owner $cfg.Lab.Owner -TimeZone $cfg.Lab.TimeZone -AdminCredential $cred | Out-Null
                        } } }
    Test        = @{ Label = 'Ring 0: run unit tests';            Run = { Show-AndRun "Invoke-Pester -Path '$PSScriptRoot\tests\DemoLabKit.Tests.ps1' -Output Detailed" } }
    SandboxTest = @{ Label = 'Ring 1: run tests in Windows Sandbox'; Run = { Show-AndRun "& '$PSScriptRoot\tests\Test-InSandbox.ps1'" } }
}

if ($Action) { & $steps[$Action].Run; return }

while ($true) {
    Write-Host "`nDemoLabKit" -ForegroundColor Yellow
    $i = 0; $keys = @($steps.Keys)
    foreach ($k in $keys) { $i++; Write-Host ("  {0}. {1}" -f $i, $steps[$k].Label) }
    Write-Host '  Q. Quit'
    $choice = Read-Host 'Choose'
    if ($choice -match '^[Qq]$') { break }
    if ($choice -match '^\d+$' -and [int]$choice -ge 1 -and [int]$choice -le $keys.Count) {
        try { & $steps[$keys[[int]$choice - 1]].Run } catch { Write-Warning $_.Exception.Message }
    }
}

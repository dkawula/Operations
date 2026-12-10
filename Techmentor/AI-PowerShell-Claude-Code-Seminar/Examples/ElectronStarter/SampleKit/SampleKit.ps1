<#
.SYNOPSIS
    A tiny kit in the seminar shape: a guided menu for people, and -Action for front ends.
    It manages a SIMULATED lab (no Azure, no Hyper-V), so the Electron starter runs anywhere.
.EXAMPLE
    ./SampleKit.ps1                                   # guided menu
.EXAMPLE
    ./SampleKit.ps1 -Action Status -OutputFormat Json
.EXAMPLE
    ./SampleKit.ps1 -Action StopVM -VMName LAB-WIN11 -WhatIf -OutputFormat Json
.EXAMPLE
    ./SampleKit.ps1 -Action ResetLab -ConfirmName rg-seminar-lab -OutputFormat Json
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [ValidateSet('Status', 'ListVMs', 'StartVM', 'StopVM', 'ResetLab')][string]$Action,
    [ValidatePattern('^LAB-[A-Z0-9-]{1,20}$')][string]$VMName,
    [string]$ConfirmName,
    [ValidateSet('Text', 'Json')][string]$OutputFormat = 'Text'
)
$ErrorActionPreference = 'Stop'
$LabName = 'rg-seminar-lab'
$state = Join-Path ([IO.Path]::GetTempPath()) 'samplekit-state.json'

function Get-LabState {
    if (Test-Path -LiteralPath $state) { return @(Get-Content -LiteralPath $state -Raw | ConvertFrom-Json) }
    @(
        [pscustomobject]@{ Name = 'LAB-DC01';  Role = 'Domain controller'; Power = 'Running'; Ip = '10.250.1.10' }
        [pscustomobject]@{ Name = 'LAB-WIN11'; Role = 'Workstation';       Power = 'Running'; Ip = '10.250.1.20' }
        [pscustomobject]@{ Name = 'LAB-SRV01'; Role = 'File server';       Power = 'Stopped'; Ip = '10.250.1.30' }
    )
}
function Save-LabState($vms) { $vms | ConvertTo-Json | Set-Content -LiteralPath $state -Encoding UTF8 }
function Write-KitLog([hashtable]$Entry) {
    $dir = Join-Path $PSScriptRoot 'logs'
    if (-not (Test-Path -LiteralPath $dir)) { New-Item -ItemType Directory -Path $dir -WhatIf:$false | Out-Null }
    $Entry.time = [DateTime]::UtcNow.ToString('o'); $Entry.operator = [Environment]::UserName; $Entry.whatIf = [bool]$WhatIfPreference
    Add-Content -LiteralPath (Join-Path $dir 'samplekit.jsonl') -Value ($Entry | ConvertTo-Json -Compress) -WhatIf:$false
}

function Invoke-KitAction {
    param([string]$Name)
    $vms = Get-LabState
    switch ($Name) {
        'Status' {
            [pscustomobject]@{ Lab = $LabName; Running = @($vms | Where-Object Power -eq 'Running').Count; Stopped = @($vms | Where-Object Power -eq 'Stopped').Count; Checked = [DateTime]::UtcNow.ToString('u') }
        }
        'ListVMs' { $vms }
        { $_ -in 'StartVM', 'StopVM' } {
            if (-not $VMName) { throw "-VMName is required for $Name." }
            $vm = $vms | Where-Object Name -eq $VMName
            if (-not $vm) { throw "No VM called $VMName in the lab." }
            $target = if ($Name -eq 'StartVM') { 'Running' } else { 'Stopped' }
            if ($PSCmdlet.ShouldProcess($VMName, "$Name (now $($vm.Power))")) {
                $vm.Power = $target; Save-LabState $vms
                Write-KitLog @{ action = $Name; target = $VMName; result = 'ok' }
                return [pscustomobject]@{ VM = $VMName; Action = $Name; Result = $target }
            }
            Write-KitLog @{ action = $Name; target = $VMName; result = 'whatif' }
            [pscustomobject]@{ VM = $VMName; Action = $Name; Result = "What if: would set $target" }
        }
        'ResetLab' {
            # Destructive: needs the lab name typed, even headless.
            if ($ConfirmName -ne $LabName) { throw "Type the lab name '$LabName' in -ConfirmName to reset it." }
            if ($PSCmdlet.ShouldProcess($LabName, 'Reset every VM to its starting state')) {
                Remove-Item -LiteralPath $state -ErrorAction SilentlyContinue
                Write-KitLog @{ action = 'ResetLab'; target = $LabName; result = 'ok' }
                return [pscustomobject]@{ Lab = $LabName; Result = 'reset' }
            }
            [pscustomobject]@{ Lab = $LabName; Result = 'What if: would reset every VM' }
        }
    }
}

if ($Action) {
    # Headless: no prompts, objects out, non-zero exit on failure.
    try {
        $out = Invoke-KitAction -Name $Action
        if ($OutputFormat -eq 'Json') { ConvertTo-Json -InputObject @($out) -Depth 5 -Compress } else { $out }
        exit 0
    } catch {
        if ($OutputFormat -eq 'Json') { ConvertTo-Json -InputObject @{ error = $_.Exception.Message } -Compress } else { Write-Error $_ }
        exit 1
    }
}

# Guided menu: defaults in brackets, B back, Q quit, colours with meaning.
while ($true) {
    Write-Host "`n SampleKit  |  lab: $LabName  |  log: logs/samplekit.jsonl" -ForegroundColor Cyan
    Write-Host '  1) Status   2) List VMs   3) Start a VM   4) Stop a VM   5) Reset lab   Q) Quit'
    $pick = Read-Host 'Choose [1]'
    if (-not $pick) { $pick = '1' }
    switch ($pick.ToUpper()) {
        '1' { Invoke-KitAction -Name Status | Format-List | Out-Host }
        '2' { Invoke-KitAction -Name ListVMs | Format-Table | Out-Host }
        { $_ -in '3', '4' } {
            $vms = @(Get-LabState); for ($i = 0; $i -lt $vms.Count; $i++) { Write-Host "  $($i+1)) $($vms[$i].Name) [$($vms[$i].Power)]" }
            $n = Read-Host 'Which VM (B = back)'
            if ($n -eq 'B') { continue }
            if ($n -notmatch '^\d+$' -or [int]$n -lt 1 -or [int]$n -gt $vms.Count) { Write-Host '  Not a number on the list.' -ForegroundColor Yellow; continue }
            $script:VMName = $vms[[int]$n - 1].Name
            $verb = if ($_ -eq '3') { 'StartVM' } else { 'StopVM' }
            if ((Read-Host "Will $verb $VMName. Go? [y/N]") -eq 'y') { Invoke-KitAction -Name $verb | Format-List | Out-Host }
        }
        '5' {
            Write-Host "  This resets every VM in $LabName." -ForegroundColor Red
            $script:ConfirmName = Read-Host "Type the lab name '$LabName' to confirm"
            try { Invoke-KitAction -Name ResetLab | Format-List | Out-Host } catch { Write-Host "  $($_.Exception.Message)" -ForegroundColor Yellow }
        }
        'Q' { return }
        default { Write-Host '  Pick 1 to 5, or Q.' -ForegroundColor Yellow }
    }
}

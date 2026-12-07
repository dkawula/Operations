<#
.SYNOPSIS
Scaffolds a new PowerShell project framework: module, config, bootstrap installer, menu with
-Action, Pester tests, CI, CLAUDE.md. The "stop writing one-off scripts" starting point (M13).
.DESCRIPTION
Every kit we built (lab kits, S2D tooling, app registration kits) ended up with the same bones.
This writes those bones in one go so Claude Code starts from a framework, not a blank file.
.EXAMPLE
.\New-PSFramework.ps1 -Name ContosoOps -Path C:\Workshop -Prereqs 'Microsoft.Graph.Authentication','Az.Accounts' -WhatIf
.EXAMPLE
.\New-PSFramework.ps1 -Name ContosoOps -Path C:\Workshop -ClaudeMd ..\..\Labs\Starter-CLAUDE.md
#>
[CmdletBinding(SupportsShouldProcess)]
param(
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z][A-Za-z0-9]{2,40}$')][string]$Name,
    [string]$Path = (Get-Location).Path,
    [string]$Author = $env:USERNAME,
    [string[]]$Prereqs = @(),
    [string]$ClaudeMd
)
$ErrorActionPreference = 'Stop'
$root = Join-Path $Path $Name
if (Test-Path $root) { throw "$root already exists. Pick another name or remove it." }

$files = [ordered]@{}

$files["$Name\Public\Get-$($Name)Status.ps1"] = @"
function Get-$($Name)Status {
    <#
    .SYNOPSIS
    Example public function. Replace with your first real one.
    .EXAMPLE
    Get-$($Name)Status -ConfigPath .\config\$Name.Config.psd1
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]`$ConfigPath)
    `$cfg = Import-$($Name)Config -Path `$ConfigPath
    [pscustomobject]@{ Name = `$cfg.General.Name; Environment = `$cfg.General.Environment; Checked = Get-Date }
}
"@

$files["$Name\Public\Import-$($Name)Config.ps1"] = @"
function Import-$($Name)Config {
    <#
    .SYNOPSIS
    Loads and validates the config file. Every environment-specific value lives there.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory)][ValidateScript({ Test-Path `$_ -PathType Leaf })][string]`$Path)
    `$cfg = Import-PowerShellDataFile -Path `$Path
    foreach (`$key in 'General') { if (-not `$cfg.ContainsKey(`$key)) { throw "Config is missing section '`$key'" } }
    if (`$cfg.General.Environment -match 'PROD') { Write-Warning 'This config targets PRODUCTION.' }
    `$cfg
}
"@

$files["$Name\$Name.psm1"] = @'
foreach ($folder in 'Private', 'Public') {
    $p = Join-Path $PSScriptRoot $folder
    if (Test-Path $p) { Get-ChildItem $p -Filter *.ps1 | ForEach-Object { . $_.FullName } }
}
'@

$files["config\$Name.Config.psd1"] = @"
# Every value someone would change per environment goes here. Never in the code.
@{
    General = @{
        Name        = '$Name'
        Environment = 'LAB'      # LAB | TEST | PROD
    }
}
"@

$prereqLines = ($Prereqs | ForEach-Object {
    "    @{ Name = '$_'; Test = { Get-Module -ListAvailable '$_' }; Install = { Install-Module '$_' -Scope CurrentUser -Force } }"
}) -join [Environment]::NewLine
$files['Install-Prereqs.ps1'] = @"
<#
.SYNOPSIS
Bootstrap: check prerequisites, list what's missing, offer to install each. Never installs without asking.
#>
[CmdletBinding()] param([switch]`$Yes)
`$prereqs = @(
    @{ Name = 'PowerShell 7.4+'; Test = { `$PSVersionTable.PSVersion -ge [version]'7.4' }; Install = { winget install --id Microsoft.PowerShell -e } }
    @{ Name = 'Pester 5';        Test = { Get-Module -ListAvailable Pester | Where-Object Version -ge '5.0' }; Install = { Install-Module Pester -MinimumVersion 5.5 -Scope CurrentUser -Force -SkipPublisherCheck } }
$prereqLines
)
foreach (`$p in `$prereqs) {
    if (& `$p.Test) { Write-Host "FOUND    `$(`$p.Name)" -ForegroundColor Green; continue }
    Write-Host "MISSING  `$(`$p.Name)" -ForegroundColor Yellow
    `$a = if (`$Yes) { 'y' } else { Read-Host "Install `$(`$p.Name)? (y/N)" }
    if (`$a -match '^[Yy]') {
        & `$p.Install
        if (`$LASTEXITCODE -and `$LASTEXITCODE -ne 0) { Write-Warning "Installer exit code `$LASTEXITCODE" }
    }
}
"@

$files["Start-$Name.ps1"] = @"
<#
.SYNOPSIS
Front door: a menu for humans, -Action for machines. Each step echoes its command first.
#>
[CmdletBinding()]
param(
    [ValidateSet('Prereqs', 'Status', 'Test')][string]`$Action,
    [string]`$ConfigPath = (Join-Path `$PSScriptRoot 'config\$Name.Config.psd1')
)
`$ErrorActionPreference = 'Stop'
Import-Module (Join-Path `$PSScriptRoot '$Name\$Name.psd1') -Force
function Show-AndRun([string]`$Command) { Write-Host "  > `$Command" -ForegroundColor DarkCyan; & ([scriptblock]::Create(`$Command)) }
`$steps = [ordered]@{
    Prereqs = @{ Label = 'Check prerequisites'; Run = { Show-AndRun "& '`$PSScriptRoot\Install-Prereqs.ps1'" } }
    Status  = @{ Label = 'Show status';         Run = { Show-AndRun "Get-$($Name)Status -ConfigPath '`$ConfigPath'" } }
    Test    = @{ Label = 'Run tests';           Run = { Show-AndRun "Invoke-Pester '`$PSScriptRoot\tests' -Output Detailed" } }
}
if (`$Action) { & `$steps[`$Action].Run; return }
while (`$true) {
    `$keys = @(`$steps.Keys); Write-Host "``n$Name" -ForegroundColor Yellow
    for (`$i = 0; `$i -lt `$keys.Count; `$i++) { Write-Host ("  {0}. {1}" -f (`$i + 1), `$steps[`$keys[`$i]].Label) }
    Write-Host '  Q. Quit'
    `$c = Read-Host 'Choose'
    if (`$c -match '^[Qq]$') { break }
    if (`$c -match '^\d+$' -and [int]`$c -ge 1 -and [int]`$c -le `$keys.Count) { try { & `$steps[`$keys[[int]`$c - 1]].Run } catch { Write-Warning `$_ } }
}
"@

$files["tests\$Name.Tests.ps1"] = @"
#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.0' }
BeforeAll { Import-Module (Join-Path (Split-Path `$PSScriptRoot -Parent) '$Name\$Name.psd1') -Force }
Describe 'Import-$($Name)Config' {
    It 'loads the sample config' {
        (Import-$($Name)Config -Path (Join-Path (Split-Path `$PSScriptRoot -Parent) 'config\$Name.Config.psd1')).General.Name | Should -Be '$Name'
    }
    It 'throws when a section is missing' {
        `$bad = Join-Path `$TestDrive 'bad.psd1'; Set-Content `$bad '@{ Other = @{} }'
        { Import-$($Name)Config -Path `$bad } | Should -Throw
    }
}
"@

$files['.github\workflows\pester.yml'] = @'
name: pester
on: [push, pull_request]
jobs:
  test:
    runs-on: windows-latest
    steps:
      - uses: actions/checkout@v4
      - shell: pwsh
        run: |
          Install-Module Pester -MinimumVersion 5.5 -Force -Scope CurrentUser
          $c = New-PesterConfiguration; $c.Run.Path = 'tests'; $c.Run.Exit = $true; $c.Output.Verbosity = 'Detailed'
          Invoke-Pester -Configuration $c
'@

$files['.gitignore'] = "out/`nlogs/`n*.log`nconfig.json`n*.bak`n*.zip`n.env`n"
$files['CHANGELOG.md'] = "# Changelog`n`n## 0.1.0`n- Scaffolded with New-PSFramework.ps1`n"
$files['README.md'] = "# $Name`n`nScaffolded framework. Start with ``.\Install-Prereqs.ps1``, then ``.\Start-$Name.ps1``.`n`n| Path | What |`n|---|---|`n| ``$Name\`` | Module: Public\ exported, Private\ helpers |`n| ``config\`` | Every environment-specific value |`n| ``Install-Prereqs.ps1`` | Bootstrap |`n| ``Start-$Name.ps1`` | Menu + -Action |`n| ``tests\`` | Pester |`n| ``CLAUDE.md`` | House rules for Claude Code |`n"
$files['CLAUDE.md'] = if ($ClaudeMd -and (Test-Path $ClaudeMd)) { Get-Content $ClaudeMd -Raw } else {
    "# CLAUDE.md`n`n- This is the $Name framework. Module in $Name\, config in config\, tests in tests\.`n- Plan first; show commands before running them; small commits on a branch.`n- No secrets, tenant IDs or customer names in code. -WhatIf on every state change. Typed confirmation for anything destructive.`n- Every new function: CmdletBinding, typed params, help, a Pester test.`n- Check `$LASTEXITCODE after az, git, winget.`n"
}

foreach ($rel in $files.Keys) {
    $target = Join-Path $root $rel
    if ($PSCmdlet.ShouldProcess($target, 'Create file')) {
        New-Item -Path (Split-Path $target -Parent) -ItemType Directory -Force | Out-Null
        Set-Content -Path $target -Value $files[$rel] -Encoding UTF8
    }
}
foreach ($d in "$Name\Private", 'out') {
    if ($PSCmdlet.ShouldProcess((Join-Path $root $d), 'Create folder')) { New-Item -Path (Join-Path $root $d) -ItemType Directory -Force | Out-Null }
}
if ($PSCmdlet.ShouldProcess("$root\$Name\$Name.psd1", 'Create module manifest')) {
    New-ModuleManifest -Path (Join-Path $root "$Name\$Name.psd1") -RootModule "$Name.psm1" -ModuleVersion '0.1.0' -Author $Author `
        -FunctionsToExport @("Get-$($Name)Status", "Import-$($Name)Config") -CmdletsToExport @() -VariablesToExport @() -AliasesToExport @()
    Write-Host "Scaffolded $root" -ForegroundColor Green
    Write-Host "Next: cd $root; git init; .\Install-Prereqs.ps1; .\Start-$Name.ps1 -Action Test" -ForegroundColor Cyan
}

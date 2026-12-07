<#
.SYNOPSIS
Bootstrap (recipe 2): check what AppRegKit needs, list what's missing, offer to install each.
#>
[CmdletBinding()]
param([switch]$Yes)

$prereqs = @(
    @{ Name = 'PowerShell 7.2+';                  Test = { $PSVersionTable.PSVersion -ge [version]'7.2' }; Install = { winget install --id Microsoft.PowerShell -e } }
    @{ Name = 'Microsoft.Graph.Authentication';   Test = { Get-Module -ListAvailable Microsoft.Graph.Authentication };   Install = { Install-Module Microsoft.Graph.Authentication -Scope CurrentUser -Force } }
    @{ Name = 'Microsoft.Graph.Applications';     Test = { Get-Module -ListAvailable Microsoft.Graph.Applications };     Install = { Install-Module Microsoft.Graph.Applications -Scope CurrentUser -Force } }
    @{ Name = 'Microsoft.Graph.Identity.DirectoryManagement'; Test = { Get-Module -ListAvailable Microsoft.Graph.Identity.DirectoryManagement }; Install = { Install-Module Microsoft.Graph.Identity.DirectoryManagement -Scope CurrentUser -Force } }
    @{ Name = 'Microsoft.Graph.Reports';          Test = { Get-Module -ListAvailable Microsoft.Graph.Reports };          Install = { Install-Module Microsoft.Graph.Reports -Scope CurrentUser -Force } }
)

$missing = @()
foreach ($p in $prereqs) {
    $ok = [bool](& $p.Test)
    '{0,-8} {1}' -f ($(if ($ok) { 'FOUND' } else { 'MISSING' })), $p.Name | Write-Host -ForegroundColor ($(if ($ok) { 'Green' } else { 'Yellow' }))
    if (-not $ok) { $missing += $p }
}
if (-not $missing) { Write-Host 'All prerequisites present.' -ForegroundColor Green; return }

foreach ($p in $missing) {
    $answer = if ($Yes) { 'y' } else { Read-Host "Install $($p.Name)? (y/N)" }
    if ($answer -match '^[Yy]') {
        & $p.Install
        if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) { Write-Warning "Installer for $($p.Name) returned exit code $LASTEXITCODE" }
        Write-Host ('{0}: {1}' -f $p.Name, $(if (& $p.Test) { 'now installed' } else { 'still missing' }))
    }
}

<#
    Entry point used by the desktop app (and any scheduled task). Runs one collection cycle and regenerates the report.
    Manual use:  .\Invoke-ADChangeTracker.ps1 -Verbose
#>
[CmdletBinding()]
param([switch]$Rebaseline, [string]$ConfigPath)
Import-Module (Join-Path $PSScriptRoot 'ADChangeTracker.psd1') -Force
$p = @{ Rebaseline = $Rebaseline }
if ($ConfigPath) { $p.ConfigPath = $ConfigPath }
Invoke-ADChangeCollection @p

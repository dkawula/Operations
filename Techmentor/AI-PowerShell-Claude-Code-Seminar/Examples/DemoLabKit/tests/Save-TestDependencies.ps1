<#
.SYNOPSIS
Run once on the HOST. Saves Pester into tests\deps so the offline sandbox can load it.
#>
[CmdletBinding()]
param([string]$PesterVersion = '5.6.1')
$deps = Join-Path $PSScriptRoot 'deps'
if (-not (Test-Path (Join-Path $deps "Pester\$PesterVersion"))) {
    New-Item -Path $deps -ItemType Directory -Force | Out-Null
    Save-Module -Name Pester -RequiredVersion $PesterVersion -Path $deps -Repository PSGallery
}
Get-ChildItem $deps

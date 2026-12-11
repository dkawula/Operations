# Archive every freshly-built MSI from dist\ into releases\
# Runs automatically as an npm postdist hook so historical versions are preserved.
$ErrorActionPreference = 'Stop'
$root    = Split-Path $PSScriptRoot -Parent
$distDir = Join-Path $root 'dist'
$relDir  = Join-Path $root 'releases'

if (-not (Test-Path $relDir)) {
    New-Item -ItemType Directory -Path $relDir | Out-Null
}

$msiFiles = Get-ChildItem -Path $distDir -Filter '*.msi' -ErrorAction SilentlyContinue
if (-not $msiFiles) {
    Write-Host "[archive] No MSI found in $distDir - nothing to archive." -ForegroundColor Yellow
    exit 0
}

foreach ($msi in $msiFiles) {
    $dest = Join-Path $relDir $msi.Name
    Copy-Item -Path $msi.FullName -Destination $dest -Force
    Write-Host ("[archive] {0} -> releases/" -f $msi.Name) -ForegroundColor Green
}

Write-Host ""
Write-Host "Release history:" -ForegroundColor Cyan
Get-ChildItem -Path $relDir -Filter '*.msi' |
    Sort-Object Name |
    Format-Table Name, @{n='Size (MB)';e={[math]::Round($_.Length/1MB,1)}}, LastWriteTime -AutoSize

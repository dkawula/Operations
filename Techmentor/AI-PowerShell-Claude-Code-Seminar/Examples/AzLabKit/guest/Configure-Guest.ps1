# Runs INSIDE the VM as SYSTEM through az vm run-command. Keep it idempotent: safe to run twice.
$ErrorActionPreference = 'Stop'
$features = 'RSAT-AD-PowerShell', 'Web-Server'
foreach ($f in $features) {
    if (-not (Get-WindowsFeature -Name $f).Installed) { Install-WindowsFeature -Name $f | Out-Null }
}
Set-TimeZone -Id 'Central Standard Time'
New-Item -Path 'C:\Lab' -ItemType Directory -Force | Out-Null
"Configured $(Get-Date -Format o)" | Set-Content -Path 'C:\Lab\configured.txt'
Get-WindowsFeature -Name $features | Select-Object Name, InstallState | ConvertTo-Json -Compress

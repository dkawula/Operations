# Runs INSIDE labNN-dc as SYSTEM, through az vm run-command (Invoke-ClassroomGuestScript adds $DomainName,
# $NetbiosName, $AdminUser and $LabPassword at the top). Idempotent: already a DC = says so and stops.
$ErrorActionPreference = 'Stop'
if (-not $DomainName -or -not $LabPassword) { throw 'Run this through Invoke-ClassroomGuestScript, which supplies the values.' }
New-Item -ItemType Directory -Path 'C:\ClassroomLab\logs' -Force | Out-Null
$state = 'unknown'
try {
    Start-Transcript -Path 'C:\ClassroomLab\logs\1-promote-dc.log' -Append | Out-Null
    if ((Get-CimInstance -ClassName Win32_ComputerSystem).DomainRole -ge 4) {
        $state = 'already-dc'
    }
    else {
        Set-TimeZone -Id 'Central Standard Time'
        Install-WindowsFeature -Name AD-Domain-Services -IncludeManagementTools | Out-Null
        $dsrm = ConvertTo-SecureString -String $LabPassword -AsPlainText -Force
        Install-ADDSForest -DomainName $DomainName -DomainNetbiosName $NetbiosName -InstallDns -SafeModeAdministratorPassword $dsrm `
            -NoRebootOnCompletion -Force -WarningAction SilentlyContinue | Out-Null
        # Reboot a few seconds AFTER run-command has collected this script's output.
        & shutdown.exe /r /t 30 /c "ClassroomLabKit: promoted to first DC of $DomainName" | Out-Null
        $state = 'promoted-rebooting'
    }
}
finally { try { Stop-Transcript | Out-Null } catch { } }
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue   # the copy held the password
'CLABRESULT:' + (@{ ok = $true; state = $state } | ConvertTo-Json -Compress)

# Runs INSIDE labNN-jump as SYSTEM. Joins the domain, then reboots. Idempotent.
$ErrorActionPreference = 'Stop'
if (-not $DomainName -or -not $LabPassword) { throw 'Run this through Invoke-ClassroomGuestScript, which supplies the values.' }
New-Item -ItemType Directory -Path 'C:\ClassroomLab\logs' -Force | Out-Null
$state = 'unknown'
try {
    Start-Transcript -Path 'C:\ClassroomLab\logs\3-join-domain.log' -Append | Out-Null
    $cs = Get-CimInstance -ClassName Win32_ComputerSystem
    if ($cs.PartOfDomain -and $cs.Domain -eq $DomainName) {
        $state = 'already-joined'
    }
    else {
        Set-TimeZone -Id 'Central Standard Time'
        # DNS per machine, the instructor's DefXDRLabKit way: VNet DNS only applies after a NIC restart, so set it
        # here. Target ONLY the real Azure NIC (the one with a default gateway): a phantom "Up" adapter with no DNS
        # client object makes Set-DnsClientServerAddress throw. DC first, Azure DNS second as a fallback.
        $nic = Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4DefaultGateway } | Select-Object -First 1
        if (-not $nic) { $nic = Get-NetIPConfiguration | Where-Object { $_.NetAdapter.Status -eq 'Up' -and $_.IPv4Address.IPAddress -notlike '169.254*' } | Select-Object -First 1 }
        Set-DnsClientServerAddress -InterfaceIndex $nic.InterfaceIndex -ServerAddresses @($DcIp, '168.63.129.16')
        Clear-DnsClientCache
        Register-DnsClient -ErrorAction SilentlyContinue
        $found = $false
        foreach ($try in 1..20) {
            try { Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV -Server $DcIp -ErrorAction Stop | Out-Null; $found = $true; break }
            catch { Start-Sleep -Seconds 15 }
        }
        if (-not $found) { throw "Can't resolve the DC's SRV record for $DomainName from $DcIp (is the DC up?)." }
        $cred = [pscredential]::new("$NetbiosName\$AdminUser", (ConvertTo-SecureString -String $LabPassword -AsPlainText -Force))
        $joined = $false
        foreach ($try in 1..5) {
            try { Add-Computer -DomainName $DomainName -Credential $cred -Force -ErrorAction Stop -WarningAction SilentlyContinue; $joined = $true; break }
            catch { $last = $_.Exception.Message; Start-Sleep -Seconds 30 }
        }
        if (-not $joined) { throw "Add-Computer failed: $last" }
        & shutdown.exe /r /t 30 /c 'ClassroomLabKit: joined the domain' | Out-Null
        $state = 'joined-rebooting'
    }
}
finally { try { Stop-Transcript | Out-Null } catch { } }
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
'CLABRESULT:' + (@{ ok = $true; state = $state } | ConvertTo-Json -Compress)

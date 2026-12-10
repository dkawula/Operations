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
        # The VNet now hands out the DC as DNS. Renew to pick it up, then wait until the DC's SRV record resolves.
        & ipconfig.exe /renew | Out-Null
        Clear-DnsClientCache
        $found = $false
        foreach ($try in 1..20) {
            try { Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV -ErrorAction Stop | Out-Null; $found = $true; break }
            catch { Start-Sleep -Seconds 15 }
        }
        if (-not $found) {
            # Belt and braces: point the NIC straight at the DC.
            Get-NetAdapter | Where-Object Status -eq 'Up' | Set-DnsClientServerAddress -ServerAddresses $DcIp
            Clear-DnsClientCache
            Resolve-DnsName -Name "_ldap._tcp.dc._msdcs.$DomainName" -Type SRV -ErrorAction Stop | Out-Null
        }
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

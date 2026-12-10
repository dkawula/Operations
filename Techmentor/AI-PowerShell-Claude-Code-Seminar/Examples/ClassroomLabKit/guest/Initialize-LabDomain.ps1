# Runs INSIDE labNN-dc as SYSTEM after the promotion reboot. Idempotent.
#  1. CLAUDE\labadmin: enabled, lab password, Domain Admins (so it is admin on the jumpbox too)
#  2. DNS forwarder to Azure DNS, so the jumpbox can reach the internet through the DC
#  3. Practice data: OUs, 20 fictional users in groups, workstation computer objects that have never signed in (Lab 8's stale targets)
$ErrorActionPreference = 'Stop'
if (-not $DomainName -or -not $LabPassword) { throw 'Run this through Invoke-ClassroomGuestScript, which supplies the values.' }
New-Item -ItemType Directory -Path 'C:\ClassroomLab\logs' -Force | Out-Null
Start-Transcript -Path 'C:\ClassroomLab\logs\2-configure-domain.log' -Append | Out-Null
try {
    # AD Web Services takes a few minutes after the first boot as a DC.
    $d = $null
    $deadline = (Get-Date).AddMinutes(8)
    while (-not $d -and (Get-Date) -lt $deadline) {
        try { $d = Get-ADDomain -ErrorAction Stop } catch { Start-Sleep -Seconds 20 }
    }
    if (-not $d) {
        'CLABRESULT:' + (@{ ok = $false; retry = $true; state = 'AD not answering yet' } | ConvertTo-Json -Compress)
        return
    }
    $base = $d.DistinguishedName
    $sid = $d.DomainSID.Value
    $pw = ConvertTo-SecureString -String $LabPassword -AsPlainText -Force

    # 1. labadmin. Promotion turns the VM's local admin into a domain account, but NOT a Domain Admin.
    $u = Get-ADUser -Filter "SamAccountName -eq '$AdminUser'"
    if (-not $u) {
        New-ADUser -Name $AdminUser -SamAccountName $AdminUser -UserPrincipalName "$AdminUser@$DomainName" -AccountPassword $pw -Enabled $true -PasswordNeverExpires $true
        $u = Get-ADUser -Filter "SamAccountName -eq '$AdminUser'"
    }
    else {
        Set-ADAccountPassword -Identity $u -Reset -NewPassword $pw
        Set-ADUser -Identity $u -PasswordNeverExpires $true -Enabled $true
    }
    $da = Get-ADGroup -Identity "$sid-512"     # Domain Admins, found by SID: names can lag right after promotion
    if (-not (Get-ADGroupMember -Identity $da | Where-Object { $_.SID -eq $u.SID })) { Add-ADGroupMember -Identity $da -Members $u }

    # 2. Internet names through Azure DNS
    try { Set-DnsServerForwarder -IPAddress '168.63.129.16' -UseRootHint $false -ErrorAction Stop } catch { Write-Warning "DNS forwarder: $($_.Exception.Message)" }
    $forwarder = (@((Get-DnsServerForwarder).IPAddress) | ForEach-Object { "$_" }) -join ','

    # 3. Practice data
    foreach ($ou in 'Lab Users', 'Groups', 'Workstations', 'Servers') {
        if (-not (Get-ADOrganizationalUnit -Filter "Name -eq '$ou'" -SearchBase $base -SearchScope OneLevel)) {
            New-ADOrganizationalUnit -Name $ou -Path $base -ProtectedFromAccidentalDeletion $false
        }
    }
    $depts = 'IT', 'Finance', 'HR', 'Sales', 'Operations'
    foreach ($g in $depts) {
        if (-not (Get-ADGroup -Filter "Name -eq 'GG-$g'")) { New-ADGroup -Name "GG-$g" -GroupScope Global -Path "OU=Groups,$base" -Description "$g staff" }
    }
    $people = 'Avery Brooks', 'Jordan Patel', 'Casey Nguyen', 'Riley Thompson', 'Morgan Diaz', 'Taylor Kim', 'Quinn Murphy', 'Jamie Rossi',
        'Drew Okafor', 'Skyler Novak', 'Reese Larsen', 'Parker Haddad', 'Rowan Silva', 'Emerson Clarke', 'Hayden Ito', 'Sage Moreau',
        'Kendall Byrne', 'Logan Petrov', 'Blake Andersen', 'Cameron Shah'
    $i = 0
    foreach ($name in $people) {
        $first, $last = $name -split ' '
        $sam = ("$first.$last").ToLower()
        $dept = $depts[$i % $depts.Count]
        if (-not (Get-ADUser -Filter "SamAccountName -eq '$sam'")) {
            $userPw = ConvertTo-SecureString -String ('Lab!' + [guid]::NewGuid().ToString('N').Substring(0, 16) + 'aZ9') -AsPlainText -Force
            New-ADUser -Name $name -GivenName $first -Surname $last -SamAccountName $sam -UserPrincipalName "$sam@$DomainName" `
                -Department $dept -Title "$dept Analyst" -Path "OU=Lab Users,$base" -AccountPassword $userPw -Enabled ($i % 7 -ne 6)
            Add-ADGroupMember -Identity "GG-$dept" -Members $sam
        }
        $i++
    }
    foreach ($n in 1..12) {
        $cn = 'WS-{0:D3}' -f $n
        if (-not (Get-ADComputer -Filter "Name -eq '$cn'")) {
            New-ADComputer -Name $cn -SamAccountName "$cn`$" -Path "OU=Workstations,$base" -Enabled $true -Description 'Practice workstation (no real machine)'
        }
    }
    # These have never signed in, so LastLogonDate is empty: Lab 8's runbook counts them as stale (IncludeNeverSignedIn).
    # Faking an old logon isn't possible: AD alone sets lastLogonTimestamp (an earlier version tried and silently got 0).
    foreach ($s in 'SRV-FILE01', 'SRV-APP01', 'SRV-SQL01') {
        if (-not (Get-ADComputer -Filter "Name -eq '$s'")) { New-ADComputer -Name $s -SamAccountName "$s`$" -Path "OU=Servers,$base" -Enabled $true }
    }
    $users = @(Get-ADUser -Filter * -SearchBase "OU=Lab Users,$base").Count
    $computers = @(Get-ADComputer -Filter * -SearchBase "OU=Workstations,$base").Count
    $stale = @(Get-ADComputer -Filter 'Enabled -eq $true' -SearchBase "OU=Workstations,$base" -Properties LastLogonDate | Where-Object { -not $_.LastLogonDate }).Count
}
finally { try { Stop-Transcript | Out-Null } catch { } }
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
'CLABRESULT:' + (@{ ok = $true; state = 'ready'; users = $users; computers = $computers; stale = $stale; forwarder = $forwarder } | ConvertTo-Json -Compress)

function Get-MailboxRiskSignal {
    <#
    .SYNOPSIS
    READ-ONLY investigation of one mailbox. Returns findings (Category, Severity, Detail, Evidence) for:
    inbox rules, forwarding, delegates and SendAs, sign-ins and MFA, and the unified audit log
    (mail access, rule changes, deletions). Nothing in the mailbox or tenant is changed.
    .EXAMPLE
    $findings = Get-MailboxRiskSignal -Mailbox pat@contoso.example -ConfigPath ./config/LegalHold.Config.psd1
    $findings | Sort-Object Severity | Format-Table Category, Severity, Detail
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Mailbox,
        [Parameter(Mandatory)][string]$ConfigPath,
        [ValidateSet('InboxRules', 'Forwarding', 'Delegates', 'SignIns', 'AuditLog')][string[]]$Check =
            @('InboxRules', 'Forwarding', 'Delegates', 'SignIns', 'AuditLog'),
        [int]$Days
    )
    $cfg = Import-LegalHoldConfig -Path $ConfigPath
    if (-not $Days) { $Days = [int]$cfg.LookbackDays }
    $since = [DateTime]::UtcNow.AddDays(-$Days)
    $sinceText = $since.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
    $upn = [uri]::EscapeDataString($Mailbox)
    $f = [System.Collections.Generic.List[object]]::new()

    if ('InboxRules' -in $Check) {
        foreach ($rule in (Get-LHGraphAll -Uri "https://graph.microsoft.com/v1.0/users/$upn/mailFolders/inbox/messageRules")) {
            $act = $rule.actions
            $targets = @($act.forwardTo) + @($act.redirectTo) + @($act.forwardAsAttachmentTo) |
                Where-Object { $_ } | ForEach-Object { $_.emailAddress.address }
            $external = @($targets | Where-Object { Test-LHExternalAddress -Address $_ -InternalDomains $cfg.InternalDomains })
            if ($external) {
                $f.Add((New-LHFinding 'InboxRules' 'High' "Rule '$($rule.displayName)' sends mail outside the company to $($external -join ', ')" $rule))
            } elseif ($act.delete -or $act.permanentDelete) {
                $f.Add((New-LHFinding 'InboxRules' 'High' "Rule '$($rule.displayName)' deletes incoming mail" $rule))
            } elseif ($act.moveToFolder -and $act.markAsRead) {
                $f.Add((New-LHFinding 'InboxRules' 'Medium' "Rule '$($rule.displayName)' marks mail read and moves it out of sight" $rule))
            } elseif ("$($rule.displayName)".Trim().Length -le 2) {
                $f.Add((New-LHFinding 'InboxRules' 'Medium' "Rule with a near-empty name '$($rule.displayName)'" $rule))
            }
        }
    }

    if ('Forwarding' -in $Check -or 'Delegates' -in $Check) { $mbx = Get-Mailbox -Identity $Mailbox -ErrorAction Stop }
    if ('Forwarding' -in $Check) {
        foreach ($addr in @($mbx.ForwardingSmtpAddress, $mbx.ForwardingAddress) | Where-Object { $_ }) {
            $sev = if (Test-LHExternalAddress -Address "$addr" -InternalDomains $cfg.InternalDomains) { 'High' } else { 'Medium' }
            $f.Add((New-LHFinding 'Forwarding' $sev "Mailbox forwards to $addr (keep a copy: $([bool]$mbx.DeliverToMailboxAndForward))" ([pscustomobject]@{ Forward = "$addr"; KeepCopy = [bool]$mbx.DeliverToMailboxAndForward })))
        }
    }

    if ('Delegates' -in $Check) {
        foreach ($perm in @(Get-MailboxPermission -Identity $Mailbox | Where-Object { -not $_.IsInherited -and "$($_.User)" -notmatch '^NT AUTHORITY\\SELF$' })) {
            $f.Add((New-LHFinding 'Delegates' 'Medium' "$($perm.User) has $(@($perm.AccessRights) -join ',') on the mailbox" $perm))
        }
        foreach ($perm in @(Get-RecipientPermission -Identity $Mailbox | Where-Object { "$($_.Trustee)" -notmatch '^NT AUTHORITY\\SELF$' })) {
            $f.Add((New-LHFinding 'Delegates' 'High' "$($perm.Trustee) can send as this mailbox" $perm))
        }
    }

    if ('SignIns' -in $Check) {
        $filter = [uri]::EscapeDataString("userPrincipalName eq '$Mailbox' and createdDateTime ge $sinceText")
        $signIns = Get-LHGraphAll -Uri "https://graph.microsoft.com/v1.0/auditLogs/signIns?`$filter=$filter&`$top=200"
        $failed = @($signIns | Where-Object { $_.status.errorCode -ne 0 })
        $legacy = @($signIns | Where-Object { $_.clientAppUsed -match 'IMAP|POP|SMTP|Exchange ActiveSync|Other clients|Authenticated SMTP' })
        $singleOk = @($signIns | Where-Object { $_.status.errorCode -eq 0 -and $_.authenticationRequirement -eq 'singleFactorAuthentication' })
        $countries = @($signIns | Where-Object { $_.status.errorCode -eq 0 } | ForEach-Object { $_.location.countryOrRegion } | Where-Object { $_ } | Sort-Object -Unique)
        if ($legacy) { $f.Add((New-LHFinding 'SignIns' 'High' "$($legacy.Count) sign-in(s) with legacy protocols that skip MFA" $legacy)) }
        if ($singleOk) { $f.Add((New-LHFinding 'SignIns' 'Medium' "$($singleOk.Count) successful sign-in(s) without MFA" $singleOk)) }
        if ($countries.Count -gt 1) { $f.Add((New-LHFinding 'SignIns' 'Medium' "Successful sign-ins from $($countries.Count) countries: $($countries -join ', ')" $countries)) }
        if ($failed.Count -ge 10) { $f.Add((New-LHFinding 'SignIns' 'Medium' "$($failed.Count) failed sign-ins in $Days days" $failed)) }
        $f.Add((New-LHFinding 'SignIns' 'Info' "$(@($signIns).Count) sign-ins reviewed since $sinceText" $null))
    }

    if ('AuditLog' -in $Check) {
        $q = Invoke-LHGraph -Method POST -Uri 'https://graph.microsoft.com/v1.0/security/auditLog/queries' -Body @{
            displayName = "LegalHoldKit $Mailbox $([DateTime]::UtcNow.ToString('yyyyMMddHHmm'))"
            filterStartDateTime = $sinceText
            filterEndDateTime = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [Globalization.CultureInfo]::InvariantCulture)
            operationFilters = @($cfg.AuditOperations)
            userPrincipalNameFilters = @($Mailbox)
        }
        $status = $q.status; $polls = 0
        while ($status -in 'notStarted', 'running' -and $polls -lt [int]$cfg.AuditMaxPolls) {
            Start-Sleep -Seconds ([int]$cfg.AuditPollSeconds)
            $status = (Invoke-LHGraph -Uri "https://graph.microsoft.com/v1.0/security/auditLog/queries/$($q.id)").status; $polls++
        }
        if ($status -ne 'succeeded') {
            $f.Add((New-LHFinding 'AuditLog' 'Info' "Audit query $($q.id) is '$status'. Re-run later; nothing is lost." $q))
        } else {
            $records = Get-LHGraphAll -Uri "https://graph.microsoft.com/v1.0/security/auditLog/queries/$($q.id)/records"
            $byOp = $records | Group-Object -Property operation
            foreach ($g in $byOp) {
                $sev = switch -Regex ($g.Name) {
                    '^(New|Set)-InboxRule$|^UpdateInboxRules$|Permission$|^Set-Mailbox$' { 'High' }
                    '^(HardDelete|SoftDelete|MoveToDeletedItems)$' { if ($g.Count -gt [int]$cfg.DeleteThreshold) { 'High' } else { 'Low' } }
                    '^MailItemsAccessed$' { 'Info' }
                    default { 'Low' }
                }
                $ips = @($g.Group | ForEach-Object { $_.clientIp } | Where-Object { $_ } | Sort-Object -Unique)
                $f.Add((New-LHFinding 'AuditLog' $sev "$($g.Count) x $($g.Name) from $($ips.Count) IP(s)" $g.Group))
            }
        }
    }

    Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'investigate'; mailbox = $Mailbox; checks = $Check; days = $Days; findings = $f.Count; high = @($f | Where-Object Severity -eq 'High').Count }
    $f.ToArray()
}

#Requires -Version 5.1
<#
    ADChangeTracker
    Near-real-time Active Directory change tracking, Sites & Services topology mapping
    and replication health reporting with an interactive, self-contained HTML report.

    Read-only against Active Directory. The single exception is Enable-ADChangeAuditing,
    which adds SACL audit entries only when explicitly invoked (ConfirmImpact = High).
    Works on Windows PowerShell 5.1 and PowerShell 7+.
#>

Set-StrictMode -Off
Add-Type -AssemblyName System.DirectoryServices -ErrorAction SilentlyContinue

$script:ModuleRoot    = $PSScriptRoot
$script:Version       = '1.0.0'
$script:SevRank       = @{ Info = 0; Low = 1; Medium = 2; High = 3; Critical = 4 }
$script:Utf8NoBom     = New-Object System.Text.UTF8Encoding($false)
$script:LogFile       = $null
$script:RunWarnings   = $null
$script:IgnoreCache   = @{}
$script:PrivilegedRids = @(512, 516, 518, 519, 520, 526, 527, 544, 548, 549, 550, 551, 552)
$script:AuditEventIds = @(1102, 4706, 4707, 4716, 4720, 4722, 4723, 4724, 4725, 4726, 4727, 4728, 4729, 4730, 4731,
                          4732, 4733, 4734, 4735, 4737, 4738, 4739, 4740, 4741, 4742, 4743, 4754, 4755, 4756, 4757,
                          4758, 4764, 4767, 4780, 4781, 4794, 5136, 5137, 5138, 5139, 5141)

#region ---------------------------------------------------------------- helpers

function Get-TrackerConfig {
    [CmdletBinding()]
    param([string]$ConfigPath = (Join-Path $script:ModuleRoot 'Config\settings.json'))

    if (-not (Test-Path -LiteralPath $ConfigPath)) { throw "Config file not found: $ConfigPath" }
    $cfg  = Get-Content -LiteralPath $ConfigPath -Raw | ConvertFrom-Json
    $root = [Environment]::ExpandEnvironmentVariables([string]$cfg.RootPath)
    if ([string]::IsNullOrWhiteSpace($root)) { $root = Join-Path $HOME 'ADRealtimeReporting' }

    $paths = [ordered]@{
        Root        = $root
        Data        = Join-Path $root 'Data'
        Snapshots   = Join-Path $root 'Data\snapshots'
        Changes     = Join-Path $root 'Data\changes'
        Events      = Join-Path $root 'Data\events'
        Replication = Join-Path $root 'Data\replication'
        Topology    = Join-Path $root 'Data\topology'
        Reports     = Join-Path $root 'Reports'
        Logs        = Join-Path $root 'Logs'
    }
    foreach ($p in $paths.Values) {
        if (-not (Test-Path -LiteralPath $p)) { New-Item -ItemType Directory -Path $p -Force | Out-Null }
    }
    $cfg | Add-Member -NotePropertyName Paths -NotePropertyValue ([pscustomobject]$paths) -Force
    $cfg | Add-Member -NotePropertyName ConfigPath -NotePropertyValue $ConfigPath -Force
    $cfg
}

function Write-TrackerLog {
    param([string]$Message, [ValidateSet('INFO', 'WARN', 'ERROR')][string]$Level = 'INFO')
    $line = '{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}' -f (Get-Date), $Level, $Message
    if ($script:LogFile) {
        try { [IO.File]::AppendAllText($script:LogFile, $line + [Environment]::NewLine, $script:Utf8NoBom) } catch { }
    }
    if ($Level -eq 'INFO') { Write-Verbose $line } else { Write-Warning $Message }
    if ($Level -ne 'INFO' -and $null -ne $script:RunWarnings) { $script:RunWarnings.Add("${Level}: $Message") }
}

function Read-JsonFile {
    param([string]$Path)
    if (-not (Test-Path -LiteralPath $Path)) { return $null }
    $raw = [IO.File]::ReadAllText($Path)
    if ([string]::IsNullOrWhiteSpace($raw)) { return $null }
    if ($PSVersionTable.PSVersion.Major -ge 6) {
        $p = @{ AsHashtable = $true; Depth = 64 }
        if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $p.DateKind = 'String' }
        return ($raw | ConvertFrom-Json @p)
    }
    Add-Type -AssemblyName System.Web.Extensions
    $ser = New-Object System.Web.Script.Serialization.JavaScriptSerializer
    $ser.MaxJsonLength = [int]::MaxValue
    $ser.RecursionLimit = 256
    return , $ser.DeserializeObject($raw)
}

function Write-JsonFile {
    param($Object, [string]$Path)
    $json = ConvertTo-Json -InputObject $Object -Depth 32 -Compress
    $tmp  = "$Path.tmp"
    [IO.File]::WriteAllText($tmp, $json, $script:Utf8NoBom)
    Move-Item -LiteralPath $tmp -Destination $Path -Force
}

function Add-DatedJsonLines {
    # Appends records to <Dir>\yyyy-MM-dd.jsonl, grouped by the UTC date in each record's T property.
    param([string]$Directory, [object[]]$Items)
    if (-not $Items -or $Items.Count -eq 0) { return }
    foreach ($g in ($Items | Group-Object { ([string]$_.T).Substring(0, 10) })) {
        $sb = New-Object System.Text.StringBuilder
        foreach ($i in $g.Group) { [void]$sb.AppendLine((ConvertTo-Json -InputObject $i -Depth 16 -Compress)) }
        [IO.File]::AppendAllText((Join-Path $Directory "$($g.Name).jsonl"), $sb.ToString(), $script:Utf8NoBom)
    }
}

function Get-JsonLinesRaw {
    # Returns a JSON array (as text) of the newest -Max lines from dated JSONL files in the range.
    param([string]$Directory, [datetime]$From, [datetime]$To, [int]$Max = 50000)
    $lines = New-Object 'System.Collections.Generic.List[string]'
    $files = Get-ChildItem -LiteralPath $Directory -Filter '*.jsonl' -ErrorAction SilentlyContinue | Where-Object {
        $d = [datetime]::MinValue
        [datetime]::TryParseExact($_.BaseName, 'yyyy-MM-dd', $null, 'None', [ref]$d) -and
        $d -ge $From.Date.AddDays(-1) -and $d -le $To.Date.AddDays(1)
    } | Sort-Object Name
    foreach ($f in $files) {
        foreach ($l in [IO.File]::ReadAllLines($f.FullName)) { if ($l.Trim()) { $lines.Add($l) } }
    }
    if ($lines.Count -gt $Max) { $lines = $lines.GetRange($lines.Count - $Max, $Max) }
    '[' + ($lines -join ',') + ']'
}

function ConvertTo-UtcIso {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    $d = [datetime]::MinValue
    if ([datetime]::TryParse([string]$Value, [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind, [ref]$d)) {
        return $d.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
    }
    [string]$Value
}

function ConvertTo-UtcDate {
    param($Value)
    if ($null -eq $Value -or "$Value" -eq '') { return [datetime]::MinValue }
    if ($Value -is [datetime]) { return $Value.ToUniversalTime() }
    [datetime]::Parse([string]$Value, [Globalization.CultureInfo]::InvariantCulture,
        [Globalization.DateTimeStyles]::RoundtripKind).ToUniversalTime()
}

function ConvertTo-GuidString {
    param($Value)
    if ($null -eq $Value) { return $null }
    if ($Value -is [guid]) { return $Value.ToString() }
    if ($Value -is [byte[]]) { return (New-Object Guid -ArgumentList (, $Value)).ToString() }
    ([string]$Value).Trim('{', '}').ToLowerInvariant()
}

function Get-RdnValue {
    # Get-RdnValue 'CN=NTDS Settings,CN=DC1,CN=Servers,CN=HQ,...' 1  ->  DC1
    param([string]$Dn, [int]$Index = 0)
    if ([string]::IsNullOrEmpty($Dn)) { return $null }
    $parts = [regex]::Split($Dn, '(?<!\\),')
    if ($Index -ge $parts.Count) { return $null }
    (($parts[$Index] -replace '^[^=]+=', '') -replace '\\,', ',')
}

function Get-ParentDn {
    param([string]$Dn)
    $parts = ([regex]'(?<!\\),').Split($Dn, 2)
    if ($parts.Count -lt 2) { return '' }
    $parts[1]
}

function Get-ShortHash {
    param([byte[]]$Bytes)
    $sha = [Security.Cryptography.SHA256]::Create()
    try { ([BitConverter]::ToString($sha.ComputeHash($Bytes)) -replace '-', '').Substring(0, 16) } finally { $sha.Dispose() }
}

function Get-ScheduleSummary {
    # 188-byte SCHEDULE blob: 20-byte header + 168 hourly bytes (low nibble = 15-minute slots).
    param([byte[]]$Bytes)
    if (-not $Bytes -or $Bytes.Length -lt 188) { return $null }
    $avail = 0
    for ($i = 20; $i -lt 188; $i++) { if (($Bytes[$i] -band 0x0F) -ne 0) { $avail++ } }
    "available $avail/168 hours"
}

function ConvertTo-ExplicitAceList {
    # Owner/DACL header plus explicit (non-inherited) ACEs as SDDL tokens, so diffs show added/removed ACEs.
    param($SecurityDescriptor)
    $out = New-Object 'System.Collections.Generic.List[string]'
    try {
        $sddl = $SecurityDescriptor.GetSecurityDescriptorSddlForm([System.Security.AccessControl.AccessControlSections]'Owner, Access')
    } catch { return $out }
    $out.Add('SD ' + ($sddl -split '\(', 2)[0])
    foreach ($m in [regex]::Matches($sddl, '\(([^)]*)\)')) {
        $f = $m.Groups[1].Value.Split(';')
        if ($f.Count -gt 1 -and $f[1] -match 'ID') { continue }   # inherited ACE
        $out.Add($m.Value)
    }
    $out
}

function ConvertTo-ValueList {
    # Normalises an AD attribute value collection to a sorted string array.
    param([string]$Name, $Collection)
    $list = New-Object 'System.Collections.Generic.List[string]'
    foreach ($v in $Collection) {
        if ($null -eq $v) { continue }
        if ($v -is [byte[]]) {
            if ($Name -in 'objectSid', 'sIDHistory', 'securityIdentifier') {
                try { $list.Add((New-Object Security.Principal.SecurityIdentifier -ArgumentList $v, 0).Value); continue } catch { }
            }
            if ($Name -eq 'schedule') { $s = Get-ScheduleSummary $v; if ($s) { $list.Add("$s (sha:$(Get-ShortHash $v))"); continue } }
            if ($v.Length -eq 16) { $list.Add((New-Object Guid -ArgumentList (, $v)).ToString()); continue }
            if ($v.Length -le 32) { $list.Add('0x' + ([BitConverter]::ToString($v) -replace '-', '')); continue }
            $list.Add(('binary {0} bytes sha:{1}' -f $v.Length, (Get-ShortHash $v))); continue
        }
        if ($v -is [datetime]) { $list.Add($v.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')); continue }
        if ($v -is [System.DirectoryServices.ActiveDirectorySecurity]) {
            foreach ($s in (ConvertTo-ExplicitAceList $v)) { $list.Add($s) }; continue
        }
        if ($v -is [System.Security.Principal.SecurityIdentifier]) { $list.Add($v.Value); continue }
        $s = [string]$v
        if ($s.Length -gt 4000) { $s = $s.Substring(0, 4000) + "... (truncated, sha:$(Get-ShortHash ([Text.Encoding]::UTF8.GetBytes($s))))" }
        $list.Add($s)
    }
    if ($list.Count -gt 1 -and $Name -ne 'nTSecurityDescriptor') { $list.Sort([StringComparer]::OrdinalIgnoreCase) }
    , $list.ToArray()
}

function Get-IgnoreSet {
    param($Cfg, [string]$Class)
    if ($script:IgnoreCache.ContainsKey($Class)) { return $script:IgnoreCache[$Class] }
    $set = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($a in @($Cfg.IgnoreAttributes)) { [void]$set.Add([string]$a) }
    $byClass = $Cfg.IgnoreAttributesByClass
    if ($byClass -and $byClass.PSObject.Properties[$Class]) {
        foreach ($a in @($byClass.$Class)) { [void]$set.Add([string]$a) }
    }
    $script:IgnoreCache[$Class] = $set
    $set
}

function ConvertTo-ObjectState {
    param($Obj, $Cfg, [string]$Partition)
    $cls   = [string]$Obj.ObjectClass
    $ign   = Get-IgnoreSet $Cfg $cls
    $attrs = @{}
    foreach ($p in $Obj.PropertyNames) {
        if ($ign.Contains($p) -or $p -cmatch 'BL$') { continue }
        $vals = ConvertTo-ValueList -Name $p -Collection $Obj[$p]
        if ($vals.Count -gt 0) { $attrs[$p] = $vals }
    }
    $sid = $null
    if ($Obj.objectSid) { $sid = [string]$Obj.objectSid.Value; if (-not $sid) { $sid = [string]$Obj.objectSid } }
    @{ D = [string]$Obj.DistinguishedName; C = $cls; P = $Partition; N = [string]$Obj.Name; S = $sid; A = $attrs }
}

function Get-NormalizedValues {
    param($Dict, [string]$Name)
    if ($null -eq $Dict -or -not $Dict.ContainsKey($Name)) { return , @() }
    $out = foreach ($x in @($Dict[$Name])) {
        if ($x -is [datetime]) { $x.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { [string]$x }
    }
    , @($out)
}

function Compare-AttributeSet {
    param($Old, $New, [string[]]$Exclude = @(), [int]$Cap = 500)
    if ($null -eq $Old) { $Old = @{} }
    if ($null -eq $New) { $New = @{} }
    $out   = New-Object 'System.Collections.Generic.List[object]'
    $names = New-Object 'System.Collections.Generic.SortedSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($k in $Old.Keys) { [void]$names.Add([string]$k) }
    foreach ($k in $New.Keys) { [void]$names.Add([string]$k) }
    $sep = [string][char]1
    foreach ($n in $names) {
        if ($Exclude -contains $n) { continue }
        $o = Get-NormalizedValues $Old $n
        $v = Get-NormalizedValues $New $n
        if (($o -join $sep) -ceq ($v -join $sep)) { continue }
        if ($o.Count -le 1 -and $v.Count -le 1) {
            $out.Add([ordered]@{ N = $n; O = $(if ($o.Count) { $o[0] } else { $null }); V = $(if ($v.Count) { $v[0] } else { $null }) })
        } else {
            $os = New-Object 'System.Collections.Generic.HashSet[string]' ([string[]]$o, [StringComparer]::Ordinal)
            $vs = New-Object 'System.Collections.Generic.HashSet[string]' ([string[]]$v, [StringComparer]::Ordinal)
            $added   = @($v | Where-Object { -not $os.Contains($_) })
            $removed = @($o | Where-Object { -not $vs.Contains($_) })
            $item = [ordered]@{ N = $n; A = @($added | Select-Object -First $Cap); R = @($removed | Select-Object -First $Cap) }
            if ($added.Count -gt $Cap -or $removed.Count -gt $Cap) { $item.More = "+$([math]::Max(0,$added.Count-$Cap)) added / +$([math]::Max(0,$removed.Count-$Cap)) removed not shown" }
            $out.Add($item)
        }
    }
    , $out.ToArray()
}

function Test-IPv4InCidr {
    param([string]$Ip, [string]$Cidr)
    $p = $Cidr.Split('/')
    if ($p.Count -ne 2) { return $false }
    $a = $null; $n = $null
    if (-not [Net.IPAddress]::TryParse($Ip, [ref]$a) -or -not [Net.IPAddress]::TryParse($p[0], [ref]$n)) { return $false }
    if ($a.AddressFamily -ne 'InterNetwork' -or $n.AddressFamily -ne 'InterNetwork') { return $false }
    $bits = [int]$p[1]
    $ab = $a.GetAddressBytes(); [Array]::Reverse($ab)
    $nb = $n.GetAddressBytes(); [Array]::Reverse($nb)
    $ai = [uint64][BitConverter]::ToUInt32($ab, 0)
    $ni = [uint64][BitConverter]::ToUInt32($nb, 0)
    $mask = if ($bits -eq 0) { [uint64]0 } else { ([uint64]4294967295 -shl (32 - $bits)) -band [uint64]4294967295 }
    (($ai -band $mask) -eq ($ni -band $mask))
}

#endregion

#region ---------------------------------------------------------------- directory change collection

function Get-TrackedPartition {
    param($Cfg, $RootDse)
    $ncs = [ordered]@{}
    $all = @($RootDse.namingContexts | ForEach-Object { [string]$_ })
    foreach ($p in @($Cfg.Partitions)) {
        $dn = switch ($p) {
            'Domain'         { [string]$RootDse.defaultNamingContext }
            'Configuration'  { [string]$RootDse.configurationNamingContext }
            'Schema'         { [string]$RootDse.schemaNamingContext }
            'DomainDnsZones' { "DC=DomainDnsZones,$($RootDse.defaultNamingContext)" }
            'ForestDnsZones' { "DC=ForestDnsZones,$($RootDse.rootDomainNamingContext)" }
            default          { $null }
        }
        if ($dn -and ($all -contains $dn)) { $ncs[$p] = $dn }
        elseif ($dn) { Write-TrackerLog "Partition $p ($dn) is not hosted on this DC; skipped." 'WARN' }
    }
    $ncs
}

function Get-ADObjectBatch {
    param([string]$Server, [string]$SearchBase, [int64]$FromUsn = -1)
    $p = @{
        Server = $Server; SearchBase = $SearchBase; SearchScope = 'Subtree'
        Properties = @('*', 'nTSecurityDescriptor'); ResultPageSize = 500; ErrorAction = 'Stop'
    }
    if ($FromUsn -ge 0) { $p.LDAPFilter = "(uSNChanged>=$FromUsn)"; $p.IncludeDeletedObjects = $true }
    else { $p.LDAPFilter = '(objectClass=*)' }
    Get-ADObject @p
}

function Test-ExcludedObject {
    param($Obj, $Cfg)
    if (@($Cfg.ExcludeClasses) -contains [string]$Obj.ObjectClass) { return $true }
    foreach ($pat in @($Cfg.ExcludeDnPatterns)) { if ($pat -and ([string]$Obj.DistinguishedName -match $pat)) { return $true } }
    $false
}

function New-ChangeRecord {
    param([string]$Type, $Obj, $Prev, $NewState, [string]$Partition, [object[]]$Attrs)
    $name = [string]$Obj.Name
    if ($Obj.'msDS-LastKnownRDN') { $name = [string]$Obj.'msDS-LastKnownRDN' }
    elseif ($Prev -and $Type -eq 'Deleted') { $name = [string]$Prev['N'] }
    $t = if ($Obj.whenChanged) { ConvertTo-UtcIso $Obj.whenChanged } else { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
    $cls = [string]$Obj.ObjectClass
    if ($Prev -and $Prev['C']) { $cls = [string]$Prev['C'] }
    $sid = $null
    if ($NewState) { $sid = $NewState['S'] } elseif ($Prev) { $sid = $Prev['S'] }
    [ordered]@{
        Id    = ([guid]::NewGuid().ToString('N')).Substring(0, 12)
        T     = $t
        Det   = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        Type  = $Type
        Cls   = $cls
        Part  = $Partition
        Dn    = [string]$Obj.DistinguishedName
        OldDn = $(if ($Prev -and $Prev['D'] -ne [string]$Obj.DistinguishedName) { [string]$Prev['D'] } else { $null })
        Name  = $name
        Guid  = ConvertTo-GuidString $Obj.ObjectGUID
        Sid   = $sid
        Sev   = 'Low'
        Why   = @()
        ODc   = $null
        OT    = $null
        Note  = $null
        Attrs = $Attrs
    }
}

function Add-OriginMetadata {
    # Uses replication metadata to find the originating DC + time for each changed attribute.
    # This answers "where/when" even when auditing is not configured.
    param($Change, [string]$Server, [string]$CurrentDn)
    # linked (DN-valued, LVR) attributes carry per-value metadata; request it whenever a multi-valued/link attribute changed
    $linked = @($Change.Attrs | Where-Object { $_.Contains('A') -or $_.N -in 'member', 'siteList', 'siteLinkList', 'msDS-MembersForAzRole', 'manager' }).Count -gt 0
    $md = @(Get-ADReplicationAttributeMetadata -Object $CurrentDn -Server $Server -IncludeDeletedObjects -ShowAllLinkedValues:$linked -ErrorAction Stop)
    $byName = @{}
    foreach ($m in $md) { if (-not $m.IsLinkValue) { $byName[[string]$m.AttributeName] = $m } }
    $latest = $null
    $names = @($Change.Attrs | ForEach-Object { $_.N })
    if ($Change.Type -eq 'Deleted') { $names = @('isDeleted') }
    elseif ($Change.Type -in 'Moved', 'Renamed') { $names += 'name' }
    foreach ($n in $names) {
        $m = $byName[$n]
        if (-not $m) { continue }
        if (-not $latest -or $m.LastOriginatingChangeTime -gt $latest.LastOriginatingChangeTime) { $latest = $m }
        $a = $Change.Attrs | Where-Object { $_.N -eq $n } | Select-Object -First 1
        if ($a) {
            $a['Dc']  = Get-RdnValue ([string]$m.LastOriginatingChangeDirectoryServerIdentity) 1
            $a['At']  = ConvertTo-UtcIso $m.LastOriginatingChangeTime
            $a['Ver'] = [int]$m.Version
        }
    }
    if ($linked) {
        foreach ($a in @($Change.Attrs)) {
            $vals = @(@($a['A']) + @($a['R']) + @($a['O']) + @($a['V']) | Where-Object { $_ })
            if (-not $vals) { continue }
            $lv = foreach ($m in $md) {
                if ($m.IsLinkValue -and [string]$m.AttributeName -eq $a.N -and $vals -contains [string]$m.AttributeValue) {
                    if (-not $latest -or $m.LastOriginatingChangeTime -gt $latest.LastOriginatingChangeTime) { $latest = $m }
                    [ordered]@{
                        V   = [string]$m.AttributeValue
                        Dc  = Get-RdnValue ([string]$m.LastOriginatingChangeDirectoryServerIdentity) 1
                        At  = ConvertTo-UtcIso $m.LastOriginatingChangeTime
                        Del = ($m.LastOriginatingDeleteTime -and $m.LastOriginatingDeleteTime.Year -gt 1601)
                    }
                }
            }
            if ($lv) {
                $a['LV'] = @($lv)
                if (-not $a['Dc']) { $n = @($lv | Sort-Object { $_.At } -Descending)[0]; $a['Dc'] = $n.Dc; $a['At'] = $n.At }
            }
        }
    }
    if ($latest) {
        $Change.ODc = Get-RdnValue ([string]$latest.LastOriginatingChangeDirectoryServerIdentity) 1
        $Change.OT  = ConvertTo-UtcIso $latest.LastOriginatingChangeTime
        $Change.T   = $Change.OT
    }
}

function Get-ChangeSeverity {
    # Rule-based severity. Returns @{ Sev = 'Critical|High|Medium|Low|Info'; Why = string[] }
    param($Change, $NewAttrs, $OldAttrs, $Cfg)
    $hits = New-Object 'System.Collections.Generic.List[object]'
    $add  = { param($s, $r) $hits.Add(@($s, $r)) }
    $cls  = [string]$Change.Cls; $type = [string]$Change.Type; $dn = [string]$Change.Dn
    if ($Change.OldDn) { $dn = "$dn | $($Change.OldDn)" }
    $names = New-Object 'System.Collections.Generic.HashSet[string]' ([StringComparer]::OrdinalIgnoreCase)
    foreach ($a in $Change.Attrs) { [void]$names.Add([string]$a.N) }
    $first = { param($d, $n) $v = Get-NormalizedValues $d $n; if ($v.Count) { $v[0] } else { $null } }
    $intOf = { param($d, $n) $v = & $first $d $n; if ($v -as [int64]) { [int64]$v } else { [int64]0 } }

    switch ($type) {
        'Created'  { & $add 'Low' 'Object created' }
        'Deleted'  { if ($cls -in 'user', 'group', 'computer', 'organizationalUnit', 'groupPolicyContainer', 'msDS-GroupManagedServiceAccount') { & $add 'High' "$cls deleted" } else { & $add 'Medium' 'Object deleted' } }
        'Moved'    { & $add 'Medium' 'Object moved'; if ($cls -eq 'organizationalUnit') { & $add 'High' 'OU moved' } }
        'Renamed'  { & $add 'Low' 'Object renamed' }
        'Restored' { & $add 'Medium' 'Object restored / re-appeared' }
        default    { & $add 'Low' 'Attribute change' }
    }
    if ($Change.Part -eq 'Schema') { & $add 'Critical' 'Schema modification' }
    if ($dn -match 'CN=AdminSDHolder,CN=System,') { & $add 'Critical' 'AdminSDHolder changed' }

    switch ($cls) {
        'nTDSConnection' {
            $opts = & $intOf $(if ($NewAttrs) { $NewAttrs } else { $OldAttrs }) 'options'
            if ($opts -band 1) { return @{ Sev = 'Info'; Why = @('KCC-generated connection object (automatic)') } }
            & $add 'High' "Manually managed connection object $($type.ToLower())"
        }
        'siteLink' {
            if ($type -eq 'Deleted') { & $add 'Critical' 'Site link deleted' }
            if ($type -eq 'Created') { & $add 'High' 'Site link created' }
            $sl = $Change.Attrs | Where-Object { $_.N -eq 'siteList' } | Select-Object -First 1
            if ($sl) { if (@($sl.R).Count -or $sl.O) { & $add 'Critical' 'Site removed from site link' } else { & $add 'High' 'Site added to site link' } }
            if ($names.Contains('cost'))        { & $add 'High' 'Site link cost changed' }
            if ($names.Contains('replInterval')) { & $add 'High' 'Site link replication interval changed' }
            if ($names.Contains('schedule'))    { & $add 'High' 'Site link schedule changed' }
            if ($names.Contains('options'))     { & $add 'High' 'Site link options changed (change notification)' }
        }
        'siteLinkBridge'     { & $add 'High' 'Site link bridge changed' }
        'interSiteTransport' { if ($names.Contains('options')) { & $add 'High' "'Bridge all site links' setting changed" } }
        'nTDSSiteSettings' {
            if ($names.Contains('options')) { & $add 'High' 'Site KCC/ISTG options changed' }
            if ($names.Contains('interSiteTopologyGenerator')) { & $add 'Medium' 'Inter-Site Topology Generator moved' }
        }
        'site' {
            if ($type -eq 'Deleted') { & $add 'Critical' 'Site deleted' }
            if ($type -eq 'Created') { & $add 'Medium' 'Site created' }
        }
        'subnet' {
            if ($names.Contains('siteObject')) { & $add 'High' 'Subnet re-assigned to a different site' }
            if ($type -in 'Created', 'Deleted') { & $add 'Medium' "Subnet $($type.ToLower())" }
        }
        'server' {
            if ($type -eq 'Moved' -and $dn -match 'CN=Sites,') { & $add 'Critical' 'DC server object moved between sites' }
            if ($type -eq 'Deleted') { & $add 'Critical' 'Server object deleted from Sites and Services' }
            if ($names.Contains('bridgeheadTransportList')) { & $add 'High' 'Preferred bridgehead server changed' }
        }
        'nTDSDSA' {
            if ($type -eq 'Deleted') { & $add 'Critical' 'NTDS Settings deleted (DC demoted / metadata cleanup)' }
            if ($type -eq 'Created') { & $add 'High' 'New domain controller (NTDS Settings created)' }
            if ($names.Contains('options')) {
                $o = & $intOf $OldAttrs 'options'; $n = & $intOf $NewAttrs 'options'
                if (($o -band 1) -and -not ($n -band 1)) { & $add 'Critical' 'Global Catalog removed' }
                if (-not ($o -band 1) -and ($n -band 1)) { & $add 'High' 'Global Catalog added' }
                if (-not ($o -band 2) -and ($n -band 2)) { & $add 'Critical' 'INBOUND replication DISABLED on DC' }
                if (-not ($o -band 4) -and ($n -band 4)) { & $add 'Critical' 'OUTBOUND replication DISABLED on DC' }
                if (($o -band 6) -and -not ($n -band 6)) { & $add 'High' 'Replication re-enabled on DC' }
                & $add 'High' 'NTDS Settings options changed'
            }
        }
        'trustedDomain'          { & $add 'Critical' "Trust $($type.ToLower())" }
        'crossRef'               { & $add 'High' 'Partition cross-reference changed' }
        'crossRefContainer'      { & $add 'High' 'Partitions container changed' }
        'domainDNS'              { & $add 'High' 'Domain-wide setting changed (password/lockout policy, MAQ, etc.)' }
        'groupPolicyContainer' {
            if ($type -eq 'Deleted') { & $add 'High' 'GPO deleted' }
            if ($names.Contains('flags')) { & $add 'High' 'GPO enabled/disabled state changed' }
            if ($names.Contains('versionNumber')) { & $add 'Medium' 'GPO settings edited' }
            if ($type -eq 'Created') { & $add 'Medium' 'GPO created' }
        }
    }

    # privileged object detection
    $priv = $false
    if ($Change.Sid -and $Change.Sid -match '-(\d+)$' -and ($script:PrivilegedRids -contains [int]$Matches[1])) { $priv = $true }
    if (@($Cfg.PrivilegedGroupNames) -contains $Change.Name) { $priv = $true }
    if ((& $first $NewAttrs 'adminCount') -eq '1' -or (& $first $OldAttrs 'adminCount') -eq '1') { $priv = $true }
    if ($cls -eq 'group' -and $names.Contains('member')) {
        if ($priv) { & $add 'Critical' 'Privileged group membership changed' } else { & $add 'Medium' 'Group membership changed' }
    }
    if ($priv) { & $add 'High' 'Change to a privileged / protected object' }
    if ($Change.Name -eq 'krbtgt') { & $add 'High' 'krbtgt account changed' }

    foreach ($n in $names) {
        switch ($n) {
            { $_ -in 'gPLink', 'gPOptions' } { & $add 'High' 'GPO link / inheritance changed' }
            'nTSecurityDescriptor' { if ($type -eq 'Modified') { & $add 'High' 'Explicit permissions (ACL) changed' } }
            'fSMORoleOwner'        { & $add 'High' 'FSMO role owner changed' }
            'msDS-Behavior-Version' { & $add 'High' 'Functional level changed' }
            { $_ -in 'tombstoneLifetime', 'msDS-DeletedObjectLifetime' } { & $add 'Critical' 'Tombstone / deleted-object lifetime changed' }
            { $_ -in 'msDS-AllowedToDelegateTo', 'msDS-AllowedToActOnBehalfOfOtherIdentity' } { & $add 'Critical' 'Kerberos delegation changed' }
            'msDS-KeyCredentialLink' { & $add 'Critical' 'Key credential (shadow credential) changed' }
            'sIDHistory'           { & $add 'Critical' 'SID history changed' }
            'servicePrincipalName' { if ($cls -eq 'user') { & $add 'High' 'SPN changed on a user account (Kerberoastable)' } else { & $add 'Low' 'SPN changed' } }
            'adminCount'           { & $add 'Medium' 'adminCount changed (protected group membership)' }
            'pwdLastSet'           { & $add 'Low' 'Password set/reset' }
            'userAccountControl' {
                if ($type -eq 'Modified') {
                    $o = & $intOf $OldAttrs 'userAccountControl'; $v = & $intOf $NewAttrs 'userAccountControl'
                    $added = $v -band (-bnot $o); $removed = $o -band (-bnot $v)
                    if ($added -band 0x80000)   { & $add 'Critical' 'Unconstrained delegation enabled' }
                    if ($added -band 0x1000000) { & $add 'Critical' 'Protocol transition delegation enabled' }
                    if ($added -band 0x400000)  { & $add 'High' 'Kerberos pre-auth disabled (AS-REP roastable)' }
                    if ($added -band 0x20)      { & $add 'High' 'Password-not-required flag set' }
                    if ($added -band 0x10000)   { & $add 'High' 'Password-never-expires set' }
                    if ($added -band 0x2)       { & $add 'Medium' 'Account disabled' }
                    if ($removed -band 0x2)     { & $add 'Medium' 'Account enabled' }
                }
            }
        }
    }

    $sev = 'Low'
    foreach ($h in $hits) { if ($script:SevRank[$h[0]] -gt $script:SevRank[$sev]) { $sev = $h[0] } }
    $why = @($hits | Where-Object { $_[0] -ne 'Low' -or $hits.Count -eq 1 } | ForEach-Object { $_[1] } | Select-Object -Unique)
    if (-not $why) { $why = @($hits | ForEach-Object { $_[1] } | Select-Object -Unique) }
    @{ Sev = $sev; Why = $why }
}

function Invoke-DirectoryDelta {
    param($Cfg, $State, [switch]$Rebaseline)
    $domain = Get-ADDomain -ErrorAction Stop
    $dc   = if ($Cfg.Server) { [string]$Cfg.Server } else { [string]$domain.PDCEmulator }
    $root = Get-ADRootDSE -Server $dc -ErrorAction Stop
    $usnNow = [int64][string]$root.highestCommittedUSN
    $dsa  = Get-ADObject -Identity ([string]$root.dsServiceName) -Server $dc -Properties invocationId -ErrorAction Stop
    $inv  = ConvertTo-GuidString $dsa.invocationId
    $ncs  = Get-TrackedPartition $Cfg $root
    $partKey = (@($ncs.Keys) | Sort-Object) -join ','
    $lastRun = ConvertTo-UtcDate $State['LastRun']

    $baseline = [bool]$Rebaseline -or -not $State['Usn'] -or $State['Dc'] -ne $dc -or $State['InvocationId'] -ne $inv -or $State['Partitions'] -ne $partKey
    foreach ($k in $ncs.Keys) { if (-not (Test-Path (Join-Path $Cfg.Paths.Snapshots "$k.json"))) { $baseline = $true } }
    if ($baseline -and $State['Usn'] -and -not $Rebaseline) {
        Write-TrackerLog "Re-baselining (tracking DC, DC database identity or partition list changed). Changes between the previous run and now are not diffed." 'WARN'
    }

    $changes = New-Object 'System.Collections.Generic.List[object]'
    $budget  = [int]$Cfg.MaxMetadataLookupsPerRun
    $names   = @{}; $gpos = @{}

    foreach ($key in $ncs.Keys) {
        $nc = $ncs[$key]
        $snapFile = Join-Path $Cfg.Paths.Snapshots "$key.json"
        if ($baseline) {
            Write-TrackerLog "Baseline snapshot of $key ($nc) from $dc"
            $snap = @{}
            foreach ($o in (Get-ADObjectBatch -Server $dc -SearchBase $nc)) {
                if (Test-ExcludedObject $o $Cfg) { continue }
                $snap[(ConvertTo-GuidString $o.ObjectGUID)] = ConvertTo-ObjectState -Obj $o -Cfg $Cfg -Partition $key
            }
            Write-JsonFile $snap $snapFile
            Write-TrackerLog "Baseline of $key complete: $($snap.Count) objects"
        } else {
            $snap = Read-JsonFile $snapFile
            if ($null -eq $snap) { $snap = @{} }
            $from = [int64]$State['Usn'] + 1
            $objs = @(Get-ADObjectBatch -Server $dc -SearchBase $nc -FromUsn $from)
            Write-TrackerLog "$key : $($objs.Count) object(s) with uSNChanged >= $from"
            $dirty = $false
            foreach ($o in $objs) {
                if (Test-ExcludedObject $o $Cfg) { continue }
                $guid = ConvertTo-GuidString $o.ObjectGUID
                $prev = $null
                if ($snap.ContainsKey($guid)) { $prev = $snap[$guid] }
                $isDel = ($o.isDeleted -eq $true)
                $chg = $null; $newState = $null
                if ($isDel) {
                    if ($prev -and -not $prev['X']) {
                        $chg = New-ChangeRecord -Type 'Deleted' -Obj $o -Prev $prev -Partition $key `
                            -Attrs (Compare-AttributeSet $prev['A'] @{} -Exclude 'nTSecurityDescriptor' -Cap 200)
                        $chg.Dn = [string]$prev['D']; $chg.OldDn = $null
                        $chg.Note = "Tombstone/recycle DN: $($o.DistinguishedName)"
                    } elseif (-not $prev) {
                        $chg = New-ChangeRecord -Type 'Deleted' -Obj $o -Partition $key -Attrs @()
                        $chg.Note = 'Object was not in the snapshot (created and deleted between polls?).'
                    }
                    $snap[$guid] = @{ D = [string]$o.DistinguishedName; C = $(if ($prev) { $prev['C'] } else { [string]$o.ObjectClass }); P = $key; X = 1; N = $(if ($chg) { $chg.Name } else { [string]$o.Name }); S = $(if ($prev) { $prev['S'] } else { $null }); A = @{} }
                    $dirty = $true
                } else {
                    $newState = ConvertTo-ObjectState -Obj $o -Cfg $Cfg -Partition $key
                    if (-not $prev) {
                        $created = ConvertTo-UtcDate $o.whenCreated
                        $type = if ($lastRun -ne [datetime]::MinValue -and $created -lt $lastRun.AddMinutes(-10)) { 'Restored' } else { 'Created' }
                        $chg = New-ChangeRecord -Type $type -Obj $o -NewState $newState -Partition $key -Attrs (Compare-AttributeSet @{} $newState['A'] -Cap 200)
                        if ($type -eq 'Restored') { $chg.Note = 'Object re-appeared (restored from Recycle Bin, or moved into tracked scope).' }
                    } elseif ($prev['X']) {
                        $chg = New-ChangeRecord -Type 'Restored' -Obj $o -Prev $prev -NewState $newState -Partition $key -Attrs (Compare-AttributeSet @{} $newState['A'] -Cap 200)
                        $chg.OldDn = $null
                    } else {
                        $attrs = Compare-AttributeSet $prev['A'] $newState['A']
                        $dnChanged = ([string]$prev['D'] -ne $newState['D'])
                        if ($attrs.Count -gt 0 -or $dnChanged) {
                            $type = 'Modified'
                            if ($dnChanged) { $type = if ((Get-ParentDn $prev['D']) -eq (Get-ParentDn $newState['D'])) { 'Renamed' } else { 'Moved' } }
                            $chg = New-ChangeRecord -Type $type -Obj $o -Prev $prev -NewState $newState -Partition $key -Attrs $attrs
                        }
                    }
                    $snap[$guid] = $newState
                    $dirty = $true
                }
                if ($chg) {
                    if ($budget -gt 0) {
                        $budget--
                        try { Add-OriginMetadata -Change $chg -Server $dc -CurrentDn ([string]$o.DistinguishedName) }
                        catch { Write-TrackerLog "Replication metadata lookup failed for $($o.DistinguishedName): $($_.Exception.Message)" 'WARN' }
                    }
                    $oldA = if ($prev) { $prev['A'] } else { $null }
                    $newA = if ($newState) { $newState['A'] } else { $null }
                    $s = Get-ChangeSeverity -Change $chg -NewAttrs $newA -OldAttrs $oldA -Cfg $Cfg
                    $chg.Sev = $s.Sev; $chg.Why = @($s.Why)
                    $changes.Add($chg)
                }
            }
            if ($dirty) { Write-JsonFile $snap $snapFile }
        }
        if ($key -eq 'Domain') {
            foreach ($g in $snap.Keys) {
                $e = $snap[$g]
                if ($e['X']) { continue }
                if ($e['S']) { $names[[string]$e['S']] = [string]$e['N'] }
                if ($e['C'] -eq 'groupPolicyContainer') {
                    $dn = Get-NormalizedValues $e['A'] 'displayName'
                    if ($dn.Count) { $names[([string]$e['N']).Trim('{', '}').ToLowerInvariant()] = $dn[0]; $gpos[([string]$e['N']).Trim('{', '}').ToLowerInvariant()] = $dn[0] }
                }
            }
            Write-JsonFile @{ Names = $names; Gpos = $gpos } (Join-Path $Cfg.Paths.Data 'names.json')
        }
    }

    Add-DatedJsonLines -Directory $Cfg.Paths.Changes -Items $changes.ToArray()
    $State['Usn'] = $usnNow
    $State['Dc'] = $dc
    $State['InvocationId'] = $inv
    $State['Partitions'] = $partKey
    @{ Changes = $changes.ToArray(); Mode = $(if ($baseline) { 'Baseline' } else { 'Delta' }); Dc = $dc; Usn = $usnNow }
}

#endregion

#region ---------------------------------------------------------------- audit events

function Get-EventSourceDc {
    param($Cfg)
    $domains = if ($Cfg.Events.Scope -eq 'Forest') { @((Get-ADForest).Domains) } else { @((Get-ADDomain).DNSRoot) }
    $dcs = foreach ($d in $domains) {
        try { Get-ADDomainController -Filter * -Server $d -ErrorAction Stop | Where-Object { -not $_.IsReadOnly } | ForEach-Object { $_.HostName } }
        catch { Write-TrackerLog "Cannot enumerate DCs in $d : $($_.Exception.Message)" 'WARN' }
    }
    @($dcs | Sort-Object -Unique)
}

function ConvertFrom-AuditEvent {
    param($Event, [string]$Dc)
    $x = [xml]$Event.ToXml()
    $d = @{}
    if ($x.Event.EventData) { foreach ($n in $x.Event.EventData.Data) { if ($n.Name) { $d[[string]$n.Name] = [string]$n.'#text' } } }
    $who = if ($d.SubjectUserName) { "$($d.SubjectDomainName)\$($d.SubjectUserName)" } else { $null }
    if ($Event.Id -eq 1102 -and $x.Event.UserData) {
        $u = $x.Event.UserData.LogFileCleared
        if ($u) { $who = "$($u.SubjectDomainName)\$($u.SubjectUserName)" }
    }
    $val = $d.AttributeValue
    if ($val -and $val.Length -gt 4000) { $val = $val.Substring(0, 4000) + '... (truncated)' }
    [ordered]@{
        T    = $Event.TimeCreated.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        Id   = [int]$Event.Id
        Dc   = ($Dc -split '\.')[0]
        Rec  = [int64]$Event.RecordId
        Who  = $who
        Guid = $(if ($d.ObjectGUID) { ConvertTo-GuidString $d.ObjectGUID } else { $null })
        Sid  = $(if ($d.TargetSid) { $d.TargetSid } else { $null })
        Dn   = $(if ($d.ObjectDN) { $d.ObjectDN } elseif ($d.OldObjectDN) { $d.OldObjectDN } else { $null })
        NewDn = $d.NewObjectDN
        Cls  = $d.ObjectClass
        Attr = $d.AttributeLDAPDisplayName
        Val  = $val
        Op   = $(switch ($d.OperationType) { '%%14674' { 'Added' } '%%14675' { 'Removed' } default { $d.OperationType } })
        Corr = $d.OpCorrelationID
        Tgt  = $(if ($d.TargetUserName) { "$($d.TargetDomainName)\$($d.TargetUserName)" } else { $null })
        Mbr  = $(if ($d.MemberName -and $d.MemberName -ne '-') { $d.MemberName } elseif ($d.MemberSid) { $d.MemberSid } else { $null })
    }
}

function Get-DirectoryAuditEvent {
    param($Cfg, $State)
    if (-not $State['EventBookmarks']) { $State['EventBookmarks'] = @{} }
    $bm  = $State['EventBookmarks']
    $max = [int]$Cfg.Events.MaxEventsPerDcPerRun
    $idx = ($script:AuditEventIds | ForEach-Object { "EventID=$_" }) -join ' or '
    $all = New-Object 'System.Collections.Generic.List[object]'
    foreach ($dc in (Get-EventSourceDc $Cfg)) {
        try {
            $last = [int64]0
            if ($bm.ContainsKey($dc)) { $last = [int64]$bm[$dc] }
            $newest = Get-WinEvent -ComputerName $dc -LogName Security -MaxEvents 1 -ErrorAction Stop
            if ($last -gt 0 -and $newest.RecordId -lt $last) {
                Write-TrackerLog "Security log on $dc was cleared (record id went backwards). Check for event 1102." 'WARN'
                $last = 0
            }
            if ($last -gt 0) {
                $oldest = Get-WinEvent -ComputerName $dc -LogName Security -MaxEvents 1 -Oldest -ErrorAction Stop
                if ($oldest.RecordId -gt $last + 1) {
                    Write-TrackerLog "Security log on $dc wrapped before it was collected ($($oldest.RecordId - $last - 1) records lost). Increase the log size or poll more often." 'WARN'
                }
            }
            # The event log XPath engine rejects queries with too many OR'd conditions ("The specified query is invalid"),
            # so query the IDs in batches of 20 and merge the results in record order.
            $evs = New-Object 'System.Collections.Generic.List[object]'
            for ($i = 0; $i -lt $script:AuditEventIds.Count; $i += 20) {
                $chunk = ($script:AuditEventIds[$i..([math]::Min($i + 19, $script:AuditEventIds.Count - 1))] | ForEach-Object { "EventID=$_" }) -join ' or '
                $xp = if ($last -gt 0) { "*[System[($chunk) and EventRecordID>$last]]" }
                      else { "*[System[($chunk) and TimeCreated[timediff(@SystemTime) <= $([int64]$Cfg.Events.InitialLookbackHours * 3600000)]]]" }
                try { foreach ($e in @(Get-WinEvent -ComputerName $dc -LogName Security -FilterXPath $xp -Oldest -MaxEvents $max -ErrorAction Stop)) { $evs.Add($e) } }
                catch { if ($_.FullyQualifiedErrorId -notmatch 'NoMatchingEventsFound' -and $_.Exception.Message -notmatch 'No events were found') { throw } }
            }
            $evs = @($evs | Sort-Object RecordId | Select-Object -First $max)
            foreach ($e in $evs) { $all.Add((ConvertFrom-AuditEvent $e $dc)) }
            if ($evs.Count) { $bm[$dc] = [int64]$evs[-1].RecordId } elseif ($last -eq 0) { $bm[$dc] = [int64]$newest.RecordId }
            if ($evs.Count -ge $max) { Write-TrackerLog "Event backlog on $dc exceeds $max per run; remaining events will be collected next run." 'WARN' }
            Write-TrackerLog "$dc : $($evs.Count) audit event(s)"
        } catch {
            Write-TrackerLog "Cannot read Security log on $dc : $($_.Exception.Message)" 'WARN'
        }
    }
    Add-DatedJsonLines -Directory $Cfg.Paths.Events -Items $all.ToArray()
    $all.ToArray()
}

#endregion

#region ---------------------------------------------------------------- sites & services topology

function Get-ADSiteTopology {
    [CmdletBinding()]
    param([string]$Server)
    if (-not $Server) { $Server = [string](Get-ADDomain).PDCEmulator }
    $root  = Get-ADRootDSE -Server $Server
    $cfgNC = [string]$root.configurationNamingContext
    $sitesBase = "CN=Sites,$cfgNC"
    $q = { param($base, $filter, $props, $scope = 'Subtree')
        @(Get-ADObject -Server $Server -SearchBase $base -SearchScope $scope -LDAPFilter $filter -Properties $props -ErrorAction Stop) }

    $forest = Get-ADForest -Server $Server
    $topo = [ordered]@{
        Generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        Forest = [ordered]@{ Name = $forest.Name; Mode = [string]$forest.ForestMode; SchemaMaster = $forest.SchemaMaster; DomainNamingMaster = $forest.DomainNamingMaster; RootDomain = $forest.RootDomain }
        Domains = @(); Trusts = @(); Sites = @(); Subnets = @(); Links = @(); Bridges = @(); Transports = @()
        Servers = @(); DCs = @(); Connections = @(); Tsl = 180
    }

    $ds = & $q "CN=Directory Service,CN=Windows NT,CN=Services,$cfgNC" '(objectClass=*)' @('tombstoneLifetime', 'msDS-DeletedObjectLifetime') 'Base'
    if ($ds -and $ds[0].tombstoneLifetime) { $topo.Tsl = [int]$ds[0].tombstoneLifetime }

    $settings = @{}
    foreach ($s in (& $q $sitesBase '(objectClass=nTDSSiteSettings)' @('options', 'interSiteTopologyGenerator'))) {
        $settings[(Get-RdnValue $s.DistinguishedName 1)] = $s
    }
    $topo.Sites = @(foreach ($s in (& $q $sitesBase '(objectClass=site)' @('description', 'location', 'gPLink', 'whenChanged') 'OneLevel')) {
        $st = $settings[[string]$s.Name]
        [ordered]@{
            Name = [string]$s.Name; Dn = [string]$s.DistinguishedName; Desc = [string]$s.description; Loc = [string]$s.location
            GpLink = [string]$s.gPLink
            Opts = $(if ($st -and $st.options) { [int]$st.options } else { 0 })
            Istg = $(if ($st -and $st.interSiteTopologyGenerator) { Get-RdnValue ([string]$st.interSiteTopologyGenerator) 1 } else { $null })
        }
    })
    $topo.Subnets = @(foreach ($s in (& $q "CN=Subnets,$sitesBase" '(objectClass=subnet)' @('siteObject', 'location', 'description'))) {
        [ordered]@{ Name = [string]$s.Name; Site = $(if ($s.siteObject) { Get-RdnValue ([string]$s.siteObject) 0 } else { $null }); Loc = [string]$s.location; Desc = [string]$s.description }
    })
    $transportBase = "CN=Inter-Site Transports,$sitesBase"
    $topo.Transports = @(foreach ($t in (& $q $transportBase '(objectClass=interSiteTransport)' @('options'))) {
        $o = if ($t.options) { [int]$t.options } else { 0 }
        [ordered]@{ Name = [string]$t.Name; Opts = $o; BridgeAll = -not [bool]($o -band 2) }
    })
    $topo.Links = @(foreach ($l in (& $q $transportBase '(objectClass=siteLink)' @('siteList', 'cost', 'replInterval', 'options', 'schedule', 'description'))) {
        $o = if ($l.options) { [int]$l.options } else { 0 }
        [ordered]@{
            Name = [string]$l.Name; Dn = [string]$l.DistinguishedName; Transport = Get-RdnValue ([string]$l.DistinguishedName) 1
            Cost = [int]$l.cost; Interval = [int]$l.replInterval; Opts = $o; Notify = [bool]($o -band 1)
            Sites = @($l.siteList | ForEach-Object { Get-RdnValue ([string]$_) 0 })
            Sched = $(if ($l.schedule) { Get-ScheduleSummary ([byte[]]$l.schedule) } else { 'always available' })
            Desc = [string]$l.description
        }
    })
    $topo.Bridges = @(foreach ($b in (& $q $transportBase '(objectClass=siteLinkBridge)' @('siteLinkList'))) {
        [ordered]@{ Name = [string]$b.Name; Transport = Get-RdnValue ([string]$b.DistinguishedName) 1; Links = @($b.siteLinkList | ForEach-Object { Get-RdnValue ([string]$_) 0 }) }
    })

    $dsas = @{}
    foreach ($d in (& $q $sitesBase '(objectClass=nTDSDSA)' @('options', 'objectCategory'))) { $dsas[(Get-ParentDn ([string]$d.DistinguishedName))] = $d }
    $topo.Servers = @(foreach ($s in (& $q $sitesBase '(objectClass=server)' @('dNSHostName', 'serverReference', 'bridgeheadTransportList'))) {
        $dsa = $dsas[[string]$s.DistinguishedName]
        [ordered]@{
            Name = [string]$s.Name; Site = Get-RdnValue ([string]$s.DistinguishedName) 2; Dns = [string]$s.dNSHostName
            HasNtds = [bool]$dsa; Bridgehead = @($s.bridgeheadTransportList | ForEach-Object { Get-RdnValue ([string]$_) 0 })
            DsaOpts = $(if ($dsa -and $dsa.options) { [int]$dsa.options } else { 0 })
        }
    })
    $topo.Connections = @(foreach ($c in (& $q $sitesBase '(objectClass=nTDSConnection)' @('fromServer', 'options', 'enabledConnection', 'transportType', 'whenCreated'))) {
        $toDsa = Get-ParentDn ([string]$c.DistinguishedName)
        $o = if ($c.options) { [int]$c.options } else { 0 }
        [ordered]@{
            Name = [string]$c.Name; From = Get-RdnValue ([string]$c.fromServer) 1; FromSite = Get-RdnValue ([string]$c.fromServer) 3
            To = Get-RdnValue $toDsa 1; ToSite = Get-RdnValue $toDsa 3; Auto = [bool]($o -band 1)
            Enabled = ($c.enabledConnection -ne $false); Opts = $o
            Transport = $(if ($c.transportType) { Get-RdnValue ([string]$c.transportType) 0 } else { 'RPC (intra-site)' })
        }
    })

    foreach ($dn in @($forest.Domains)) {
        try {
            $d = Get-ADDomain -Server $dn -ErrorAction Stop
            $topo.Domains += [ordered]@{ Name = $d.DNSRoot; NetBIOS = $d.NetBIOSName; Mode = [string]$d.DomainMode; PDC = $d.PDCEmulator; RID = $d.RIDMaster; Infra = $d.InfrastructureMaster }
            foreach ($dc in (Get-ADDomainController -Filter * -Server $dn -ErrorAction Stop)) {
                $srv = $topo.Servers | Where-Object { $_.Name -eq $dc.Name } | Select-Object -First 1
                $opts = if ($srv) { [int]$srv.DsaOpts } else { 0 }
                $topo.DCs += [ordered]@{
                    Name = $dc.Name; Host = $dc.HostName; Site = $dc.Site; Domain = $dc.Domain; Ip = $dc.IPv4Address
                    Os = $dc.OperatingSystem; Gc = [bool]$dc.IsGlobalCatalog; Ro = [bool]$dc.IsReadOnly
                    Roles = @($dc.OperationMasterRoles | ForEach-Object { [string]$_ })
                    InboundDisabled = [bool]($opts -band 2); OutboundDisabled = [bool]($opts -band 4)
                }
            }
            foreach ($t in (Get-ADTrust -Filter * -Server $dn -ErrorAction SilentlyContinue)) {
                $topo.Trusts += [ordered]@{ Source = $d.DNSRoot; Target = $t.Target; Direction = [string]$t.Direction; Type = [string]$t.TrustType; ForestTransitive = [bool]$t.ForestTransitive; Selective = [bool]$t.SelectiveAuthentication; SidFiltering = [bool]$t.SIDFilteringQuarantined }
            }
        } catch { Write-TrackerLog "Topology: cannot query domain $dn : $($_.Exception.Message)" 'WARN' }
    }
    $topo
}

function Get-ADReplicationHealth {
    [CmdletBinding()]
    param($Topology, $Cfg)
    $now = (Get-Date).ToUniversalTime()
    $intraStale = [int]$Cfg.Replication.IntraSiteStaleMinutes
    $mult = [int]$Cfg.Replication.InterSiteStaleMultiplier
    $tslDays = [int]$Topology.Tsl
    $partners = New-Object 'System.Collections.Generic.List[object]'
    $failures = New-Object 'System.Collections.Generic.List[object]'
    $dcState  = New-Object 'System.Collections.Generic.List[object]'
    $siteOf = @{}; foreach ($d in $Topology.DCs) { $siteOf[[string]$d.Name] = [string]$d.Site }

    foreach ($dc in $Topology.DCs) {
        $st = [ordered]@{ Dc = $dc.Name; Host = $dc.Host; Reachable = $false; Error = $null; SkewSec = $null; Usn = $null }
        try {
            $r = Get-ADRootDSE -Server $dc.Host -ErrorAction Stop
            $st.Reachable = $true
            $st.Usn = [string]$r.highestCommittedUSN
            $ct = [string]$r.currentTime
            $t = [datetime]::MinValue
            if ([datetime]::TryParseExact($ct, 'yyyyMMddHHmmss.0Z', [Globalization.CultureInfo]::InvariantCulture, 'AssumeUniversal,AdjustToUniversal', [ref]$t)) {
                $st.SkewSec = [math]::Round(($t - $now).TotalSeconds)
            } elseif ($r.currentTime -is [datetime]) { $st.SkewSec = [math]::Round(($r.currentTime.ToUniversalTime() - $now).TotalSeconds) }

            foreach ($m in (Get-ADReplicationPartnerMetadata -Target $dc.Host -Partition * -ErrorAction Stop)) {
                $p = Get-RdnValue ([string]$m.Partner) 1
                $pSite = Get-RdnValue ([string]$m.Partner) 3
                $inter = ($pSite -and $pSite -ne $dc.Site)
                $limit = $intraStale
                if ($inter) {
                    $lk = @($Topology.Links | Where-Object { $_.Sites -contains $dc.Site -and $_.Sites -contains $pSite } | Sort-Object Interval)
                    $iv = if ($lk) { [int]$lk[0].Interval } else { 180 }
                    $limit = [math]::Max(60, $iv * $mult)
                }
                $succ = $m.LastReplicationSuccess
                $age = if ($succ -and $succ.Year -gt 1601) { [math]::Round(($now - $succ.ToUniversalTime()).TotalMinutes) } else { $null }
                $status = 'OK'
                if ([int]$m.ConsecutiveReplicationFailures -gt 0 -or ([int64]$m.LastReplicationResult -ne 0)) { $status = 'Failing' }
                elseif ($null -eq $age -or $age -gt $limit) { $status = 'Stale' }
                $tomb = ($null -ne $age -and $age -gt ($tslDays * 1440 * 0.5))
                $partners.Add([ordered]@{
                    Dc = $dc.Name; Site = $dc.Site; Partner = $p; PartnerSite = $pSite; Partition = [string]$m.Partition
                    Inter = [bool]$inter; LastAttempt = ConvertTo-UtcIso $m.LastReplicationAttempt; LastSuccess = ConvertTo-UtcIso $succ
                    AgeMin = $age; LimitMin = $limit; Result = [int64]$m.LastReplicationResult
                    Fails = [int]$m.ConsecutiveReplicationFailures; Status = $status; TombstoneRisk = $tomb
                })
            }
            foreach ($f in (Get-ADReplicationFailure -Target $dc.Host -ErrorAction SilentlyContinue)) {
                if (-not $f -or [int]$f.FailureCount -eq 0) { continue }
                $failures.Add([ordered]@{
                    Dc = $dc.Name; Partner = Get-RdnValue ([string]$f.Partner) 1; Count = [int]$f.FailureCount; Type = [string]$f.FailureType
                    First = ConvertTo-UtcIso $f.FirstFailureTime; LastError = [int64]$f.LastError
                })
            }
        } catch {
            $st.Error = $_.Exception.Message
            Write-TrackerLog "Replication health: $($dc.Host) : $($_.Exception.Message)" 'WARN'
        }
        $dcState.Add($st)
    }
    $summary = [ordered]@{
        T = $now.ToString('yyyy-MM-ddTHH:mm:ssZ'); DCs = $dcState.Count
        Unreachable = @($dcState | Where-Object { -not $_.Reachable }).Count
        Links = $partners.Count
        Failing = @($partners | Where-Object { $_.Status -eq 'Failing' }).Count
        Stale = @($partners | Where-Object { $_.Status -eq 'Stale' }).Count
    }
    [ordered]@{ Generated = $summary.T; Summary = $summary; DcState = $dcState.ToArray(); Partners = $partners.ToArray(); Failures = $failures.ToArray() }
}

function Get-NetlogonNoClientSite {
    param($Topology, $Cfg)
    $agg = @{}
    foreach ($dc in $Topology.DCs) {
        $path = "\\$($dc.Host)\admin$\debug\netlogon.log"
        try {
            foreach ($l in (Get-Content -LiteralPath $path -Tail ([int]$Cfg.Netlogon.TailLines) -ErrorAction Stop)) {
                if ($l -match '^(\S+ \S+) .*NO_CLIENT_SITE:\s+(\S+)\s+(\S+)') {
                    $ip = $Matches[3]
                    if (-not $agg.ContainsKey($ip)) { $agg[$ip] = [ordered]@{ Ip = $ip; Computer = $Matches[2]; Count = 0; Last = $null; Dcs = @() } }
                    $agg[$ip].Count++; $agg[$ip].Last = $Matches[1]; $agg[$ip].Computer = $Matches[2]
                    if ($agg[$ip].Dcs -notcontains $dc.Name) { $agg[$ip].Dcs += $dc.Name }
                }
            }
        } catch { Write-TrackerLog "Netlogon: cannot read $path : $($_.Exception.Message)" 'WARN' }
    }
    @($agg.Values | Sort-Object { - $_.Count })
}

function Test-TopologyRule {
    param($Topology, $Health)
    $r = New-Object 'System.Collections.Generic.List[object]'
    $add = { param($sev, $rule, $target, $detail) $r.Add([ordered]@{ Sev = $sev; Rule = $rule; Target = $target; Detail = $detail }) }
    $T = $Topology
    $bridgeAll = -not @($T.Transports | Where-Object { $_.Name -eq 'IP' -and -not $_.BridgeAll }).Count
    $noDc = New-Object 'System.Collections.Generic.List[string]'

    foreach ($s in $T.Sites) {
        $dcs = @($T.DCs | Where-Object { $_.Site -eq $s.Name })
        $links = @($T.Links | Where-Object { $_.Sites -contains $s.Name })
        $subs = @($T.Subnets | Where-Object { $_.Site -eq $s.Name })
        if (-not $links -and @($T.Sites).Count -gt 1) { & $add 'Fail' 'Site is not in any site link (replication island)' $s.Name 'Add the site to a site link or it cannot replicate with other sites.' }
        if (-not $dcs) { $noDc.Add($s.Name) }
        elseif (-not @($dcs | Where-Object { $_.Gc })) { & $add 'Warn' 'Site has DCs but no Global Catalog' $s.Name 'Logons need a GC (unless Universal Group Membership Caching is enabled).' }
        if (-not $subs) { & $add 'Warn' 'Site has no subnets' $s.Name 'No client can be mapped to this site.' }
        if ($s.Istg -and $dcs -and -not @($dcs | Where-Object { $_.Name -eq $s.Istg })) { & $add 'Warn' 'ISTG is not a DC in this site' $s.Name "interSiteTopologyGenerator = $($s.Istg)" }
        if ($s.Opts -band 1) { & $add 'Warn' 'Intra-site KCC disabled' $s.Name 'Automatic intra-site topology generation is disabled for this site.' }
        if ($s.Opts -band 16) { & $add 'Warn' 'Inter-site KCC disabled' $s.Name 'Automatic inter-site topology generation is disabled; connections must be managed by hand.' }
    }
    if ($noDc.Count) {
        & $add 'Info' "$($noDc.Count) site(s) have no domain controller" ($noDc -join ', ') 'Normal for branch sites; clients authenticate through automatic site coverage from the lowest-cost site with a DC.'
    }
    foreach ($l in $T.Links) {
        if (@($l.Sites).Count -lt 2) { & $add 'Fail' 'Site link contains fewer than two sites' $l.Name 'A link with one site does not replicate anything.' }
        if ($l.Sched -and $l.Sched -notmatch 'always|168/168') { & $add 'Info' 'Site link has a restricted schedule' $l.Name $l.Sched }
    }
    if (@($T.Links).Count -gt 1 -and -not @($T.Links | Where-Object { $_.Cost -ne 100 }).Count) { & $add 'Info' 'All site links use the default cost (100)' 'Site links' 'Costs have not been tuned to reflect the WAN; the KCC cannot prefer faster paths.' }
    if (-not $bridgeAll) { & $add 'Info' "'Bridge all site links' is disabled for IP" 'IP transport' 'Replication between non-adjacent sites requires explicit site link bridges.' }
    foreach ($s in $T.Subnets) {
        if (-not $s.Site) { & $add 'Fail' 'Subnet not associated with a site' $s.Name 'Clients in this subnet cannot be mapped to a site.' }
    }
    foreach ($d in $T.DCs) {
        if ($d.Ip) {
            $own = @($T.Subnets | Where-Object { $_.Site -eq $d.Site })
            $inOwn = @($own | Where-Object { Test-IPv4InCidr $d.Ip $_.Name }).Count -gt 0
            if (-not $inOwn) {
                $other = @($T.Subnets | Where-Object { Test-IPv4InCidr $d.Ip $_.Name } | ForEach-Object { $_.Site } | Select-Object -Unique)
                $detail = if ($other) { "IP $($d.Ip) belongs to a subnet of site(s): $($other -join ', ')" } else { "IP $($d.Ip) is not in any defined subnet" }
                & $add 'Fail' 'DC IP address is not in a subnet of its own site' $d.Name $detail
            }
        }
        if ($d.InboundDisabled)  { & $add 'Fail' 'Inbound replication disabled' $d.Name 'repadmin /options DISABLE_INBOUND_REPL is set.' }
        if ($d.OutboundDisabled) { & $add 'Fail' 'Outbound replication disabled' $d.Name 'repadmin /options DISABLE_OUTBOUND_REPL is set.' }
        if (@($T.DCs).Count -gt 1 -and -not @($T.Connections | Where-Object { $_.To -eq $d.Name }).Count) {
            & $add 'Fail' 'DC has no inbound connection objects' $d.Name 'The DC is not receiving replication from any partner.'
        }
    }
    foreach ($s in $T.Servers) {
        if (-not $s.HasNtds) { & $add 'Warn' 'Server object without NTDS Settings' "$($s.Name) ($($s.Site))" 'Possible leftover from a demoted DC; clean up if no longer used.' }
    }
    foreach ($c in $T.Connections) {
        if (-not $c.Enabled) { & $add 'Warn' 'Connection object disabled' "$($c.From) -> $($c.To)" $c.Name }
    }
    if ($Health) {
        foreach ($s in $Health.DcState) {
            if (-not $s.Reachable) { & $add 'Fail' 'DC unreachable' $s.Dc $s.Error }
            elseif ($null -ne $s.SkewSec -and [math]::Abs($s.SkewSec) -gt 300) { & $add 'Fail' 'Clock skew over 5 minutes (Kerberos will fail)' $s.Dc "$($s.SkewSec)s" }
            elseif ($null -ne $s.SkewSec -and [math]::Abs($s.SkewSec) -gt 60) { & $add 'Warn' 'Clock skew over 60 seconds' $s.Dc "$($s.SkewSec)s" }
        }
        foreach ($p in $Health.Partners) {
            if ($p.Status -eq 'Failing') { & $add 'Fail' 'Replication failing' "$($p.Partner) -> $($p.Dc)" "$($p.Partition): error $($p.Result), $($p.Fails) consecutive failure(s)" }
            if ($p.TombstoneRisk) { & $add 'Fail' 'Replication age exceeds half the tombstone lifetime' "$($p.Partner) -> $($p.Dc)" "$($p.Partition): last success $($p.LastSuccess)" }
        }
    }
    if (-not @($r | Where-Object { $_.Sev -in 'Fail', 'Warn' }).Count) { & $add 'Pass' 'All topology checks passed' 'Forest' '' }
    $r.ToArray()
}

#endregion

#region ---------------------------------------------------------------- alerts

function Send-TrackerAlert {
    param($Cfg, [object[]]$Items)
    if (-not $Cfg.Alerts.Enabled -or -not $Items -or $Items.Count -eq 0) { return }
    $lines = $Items | Select-Object -First 25 | ForEach-Object { "[$($_.Sev)] $($_.Text)" }
    $more = if ($Items.Count -gt 25) { "`n... and $($Items.Count - 25) more" } else { '' }
    $body = "AD Change Tracker - $($Items.Count) alert(s) on $env:USERDNSDOMAIN`n`n" + ($lines -join "`n") + $more
    if ($Cfg.Alerts.TeamsWebhookUrl) {
        try { Invoke-RestMethod -Method Post -Uri $Cfg.Alerts.TeamsWebhookUrl -ContentType 'application/json' -Body (@{ text = $body.Replace("`n", "<br>") } | ConvertTo-Json) -ErrorAction Stop | Out-Null }
        catch { Write-TrackerLog "Teams alert failed: $($_.Exception.Message)" 'WARN' }
    }
    $smtp = $Cfg.Alerts.Smtp
    if ($smtp -and $smtp.Server -and $smtp.From -and @($smtp.To).Count) {
        try {
            $msg = New-Object Net.Mail.MailMessage
            $msg.From = $smtp.From; foreach ($t in @($smtp.To)) { $msg.To.Add($t) }
            $msg.Subject = "AD Change Tracker: $($Items.Count) alert(s)"; $msg.Body = $body
            $client = New-Object Net.Mail.SmtpClient($smtp.Server, [int]$smtp.Port)
            $client.EnableSsl = [bool]$smtp.UseSsl; $client.UseDefaultCredentials = $true
            $client.Send($msg); $msg.Dispose()
        } catch { Write-TrackerLog "SMTP alert failed: $($_.Exception.Message)" 'WARN' }
    }
}

#endregion

#region ---------------------------------------------------------------- main entry points

function Invoke-ADChangeCollection {
    <#
    .SYNOPSIS  Runs one collection cycle: directory delta, audit events, topology, replication health, report.
    #>
    [CmdletBinding()]
    param([string]$ConfigPath, [switch]$Rebaseline, [switch]$SkipReport)

    $cfg = if ($ConfigPath) { Get-TrackerConfig -ConfigPath $ConfigPath } else { Get-TrackerConfig }
    $script:LogFile = Join-Path $cfg.Paths.Logs ('collector-{0:yyyy-MM}.log' -f (Get-Date))
    $script:RunWarnings = New-Object 'System.Collections.Generic.List[string]'
    $script:IgnoreCache = @{}

    $mutex = New-Object System.Threading.Mutex($false, 'Global\ADChangeTracker')
    $owned = $false
    try { $owned = $mutex.WaitOne(0) } catch [System.Threading.AbandonedMutexException] { $owned = $true }
    if (-not $owned) { Write-TrackerLog 'Another collection run is in progress; exiting.' 'WARN'; return }

    $sw = [Diagnostics.Stopwatch]::StartNew()
    $status = [ordered]@{
        LastRun = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); Computer = $env:COMPUTERNAME
        RunAs = [Security.Principal.WindowsIdentity]::GetCurrent().Name; Mode = ''; Dc = ''; Changes = 0; Events = 0
        DurationSec = 0; IntervalMinutes = [int]$cfg.IntervalMinutes; Warnings = @(); Version = $script:Version
    }
    $alerts = New-Object 'System.Collections.Generic.List[object]'
    try {
        Import-Module ActiveDirectory -ErrorAction Stop -Verbose:$false
        Write-TrackerLog "=== Collection start (v$($script:Version)) ==="
        $statePath = Join-Path $cfg.Paths.Data 'state.json'
        $state = Read-JsonFile $statePath
        if ($null -eq $state) { $state = @{} }
        $minRank = $script:SevRank[[string]$cfg.Alerts.MinSeverity]; if ($null -eq $minRank) { $minRank = 3 }

        # 1. Directory changes (USN delta + snapshot diff)
        try {
            $r = Invoke-DirectoryDelta -Cfg $cfg -State $state -Rebaseline:$Rebaseline
            $status.Mode = $r.Mode; $status.Dc = $r.Dc; $status.Changes = @($r.Changes).Count
            foreach ($c in $r.Changes) {
                if ($script:SevRank[$c.Sev] -ge $minRank) { $alerts.Add(@{ Sev = $c.Sev; Text = "$($c.Type) $($c.Cls) '$($c.Name)' - $(@($c.Why) -join '; ') (origin $($c.ODc))" }) }
            }
        } catch { Write-TrackerLog "Directory change collection failed: $($_.Exception.Message)" 'ERROR' }

        # 2. Security audit events (who)
        if ($cfg.Events.Enabled) {
            try {
                $ev = Get-DirectoryAuditEvent -Cfg $cfg -State $state
                $status.Events = @($ev).Count
                foreach ($e in @($ev | Where-Object { $_.Id -in 1102, 4706, 4707, 4716, 4794 })) { $alerts.Add(@{ Sev = 'Critical'; Text = "Event $($e.Id) on $($e.Dc) by $($e.Who)" }) }
            } catch { Write-TrackerLog "Audit event collection failed: $($_.Exception.Message)" 'ERROR' }
        }
        $state['LastRun'] = $status.LastRun
        Write-JsonFile $state $statePath

        # 3. Sites & Services topology, replication health, topology rules
        $topo = $null; $health = $null
        try {
            $topo = Get-ADSiteTopology -Server $(if ($status.Dc) { $status.Dc } else { $null })
            Write-JsonFile $topo (Join-Path $cfg.Paths.Topology 'latest.json')
        } catch { Write-TrackerLog "Topology collection failed: $($_.Exception.Message)" 'ERROR' }
        if ($topo -and $cfg.Replication.Enabled) {
            try {
                $prevHealth = Read-JsonFile (Join-Path $cfg.Paths.Replication 'latest.json')
                $health = Get-ADReplicationHealth -Topology $topo -Cfg $cfg
                Write-JsonFile $health (Join-Path $cfg.Paths.Replication 'latest.json')
                Add-DatedJsonLines -Directory $cfg.Paths.Replication -Items @($health.Summary)
                $prevFail = @{}
                if ($prevHealth) { foreach ($p in @($prevHealth['Partners'])) { if ($p['Status'] -eq 'Failing') { $prevFail["$($p['Dc'])|$($p['Partner'])|$($p['Partition'])"] = 1 } } }
                foreach ($p in $health.Partners) {
                    if ($p.Status -eq 'Failing' -and -not $prevFail.ContainsKey("$($p.Dc)|$($p.Partner)|$($p.Partition)")) {
                        $alerts.Add(@{ Sev = 'Critical'; Text = "Replication failing $($p.Partner) -> $($p.Dc) [$($p.Partition)] error $($p.Result)" })
                    }
                }
            } catch { Write-TrackerLog "Replication health failed: $($_.Exception.Message)" 'ERROR' }
        }
        if ($topo) {
            try {
                $prevRules = Read-JsonFile (Join-Path $cfg.Paths.Topology 'rules.json')
                $rules = Test-TopologyRule -Topology $topo -Health $health
                Write-JsonFile $rules (Join-Path $cfg.Paths.Topology 'rules.json')
                $prevKeys = @{}; foreach ($x in @($prevRules)) { if ($x) { $prevKeys["$($x['Rule'])|$($x['Target'])"] = 1 } }
                foreach ($x in @($rules | Where-Object { $_.Sev -eq 'Fail' })) {
                    if (-not $prevKeys.ContainsKey("$($x.Rule)|$($x.Target)") -and $x.Rule -ne 'Replication failing') { $alerts.Add(@{ Sev = 'High'; Text = "Topology check failed: $($x.Rule) - $($x.Target) $($x.Detail)" }) }
                }
            } catch { Write-TrackerLog "Topology rules failed: $($_.Exception.Message)" 'ERROR' }
            if ($cfg.Netlogon.Enabled) {
                try { Write-JsonFile @(Get-NetlogonNoClientSite -Topology $topo -Cfg $cfg) (Join-Path $cfg.Paths.Topology 'noclientsite.json') }
                catch { Write-TrackerLog "Netlogon parsing failed: $($_.Exception.Message)" 'WARN' }
            }
        }

        # 4. Alerts (never on the baseline run)
        if ($status.Mode -ne 'Baseline') { Send-TrackerAlert -Cfg $cfg -Items $alerts.ToArray() }

        # 5. Retention
        $cut = (Get-Date).Date.AddDays(-[int]$cfg.RetentionDays)
        foreach ($dir in $cfg.Paths.Changes, $cfg.Paths.Events, $cfg.Paths.Replication) {
            Get-ChildItem -LiteralPath $dir -Filter '*.jsonl' -ErrorAction SilentlyContinue | Where-Object {
                $d = [datetime]::MinValue
                [datetime]::TryParseExact($_.BaseName, 'yyyy-MM-dd', $null, 'None', [ref]$d) -and $d -lt $cut
            } | Remove-Item -Force -ErrorAction SilentlyContinue
        }
    } catch {
        Write-TrackerLog "Collection run failed: $($_.Exception.Message)" 'ERROR'
    } finally {
        $status.DurationSec = [math]::Round($sw.Elapsed.TotalSeconds, 1)
        $status.Warnings = @($script:RunWarnings)
        try { Write-JsonFile $status (Join-Path $cfg.Paths.Data 'status.json') } catch { }
        Write-TrackerLog "=== Collection end: mode=$($status.Mode) changes=$($status.Changes) events=$($status.Events) in $($status.DurationSec)s ==="
        if (-not $SkipReport) {
            try { New-ADChangeReport -ConfigPath $cfg.ConfigPath | Out-Null } catch { Write-TrackerLog "Report generation failed: $($_.Exception.Message)" 'ERROR' }
        }
        $mutex.ReleaseMutex(); $mutex.Dispose()
    }
    [pscustomobject]$status
}

function New-ADChangeReport {
    <#
    .SYNOPSIS  Builds the self-contained interactive HTML report (default: Reports\index.html, last N days).
    .EXAMPLE   New-ADChangeReport -From '2026-11-01' -To '2026-11-30' -OutFile "$HOME\Desktop\AD-Nov.html"
    #>
    [CmdletBinding()]
    param([string]$ConfigPath, [int]$Days, [datetime]$From, [datetime]$To, [string]$OutFile)
    $cfg = if ($ConfigPath) { Get-TrackerConfig -ConfigPath $ConfigPath } else { Get-TrackerConfig }
    if (-not $Days) { $Days = [int]$cfg.Report.Days }
    if (-not $PSBoundParameters.ContainsKey('To')) { $To = (Get-Date).ToUniversalTime() }
    if (-not $PSBoundParameters.ContainsKey('From')) { $From = $To.AddDays(-$Days) }
    if (-not $OutFile) { $OutFile = Join-Path $cfg.Paths.Reports 'index.html' }

    $raw = {
        param($p, $default = 'null')
        if (Test-Path -LiteralPath $p) { $t = [IO.File]::ReadAllText($p); if ($t.Trim()) { return $t } }
        $default
    }
    $changes = Get-JsonLinesRaw -Directory $cfg.Paths.Changes -From $From -To $To -Max ([int]$cfg.Report.MaxChanges)
    $events  = Get-JsonLinesRaw -Directory $cfg.Paths.Events -From $From -To $To -Max ([int]$cfg.Report.MaxEvents)
    $trend   = Get-JsonLinesRaw -Directory $cfg.Paths.Replication -From $To.AddDays(-7) -To $To -Max 5000

    # only embed SID -> name entries referenced by the embedded data
    $names = '{}'; $gpos = '{}'
    $nm = Read-JsonFile (Join-Path $cfg.Paths.Data 'names.json')
    if ($nm) {
        $sub = @{}
        $txt = $changes + $events
        foreach ($m in [regex]::Matches($txt, 'S-1-5-21-\d+-\d+-\d+-\d+')) { $k = $m.Value; if (-not $sub.ContainsKey($k) -and $nm['Names'].ContainsKey($k)) { $sub[$k] = $nm['Names'][$k] } }
        $names = ConvertTo-Json -InputObject $sub -Compress
        $gpos = ConvertTo-Json -InputObject $nm['Gpos'] -Compress
        if (-not $gpos -or $gpos -eq 'null') { $gpos = '{}' }
    }
    $meta = ConvertTo-Json -Compress -InputObject ([ordered]@{
        Generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); Domain = $env:USERDNSDOMAIN
        From = $From.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); To = $To.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
        Refresh = [int]$cfg.Report.AutoRefreshSeconds; Interval = [int]$cfg.IntervalMinutes; Version = $script:Version
        Live = (-not $PSBoundParameters.ContainsKey('To'))
    })
    $data = '{"meta":' + $meta +
        ',"changes":' + $changes + ',"events":' + $events + ',"trend":' + $trend +
        ',"topology":' + (& $raw (Join-Path $cfg.Paths.Topology 'latest.json')) +
        ',"rules":' + (& $raw (Join-Path $cfg.Paths.Topology 'rules.json') '[]') +
        ',"noClientSite":' + (& $raw (Join-Path $cfg.Paths.Topology 'noclientsite.json') '[]') +
        ',"replication":' + (& $raw (Join-Path $cfg.Paths.Replication 'latest.json')) +
        ',"status":' + (& $raw (Join-Path $cfg.Paths.Data 'status.json')) +
        ',"names":' + $names + ',"gpos":' + $gpos + '}'
    $template = [IO.File]::ReadAllText((Join-Path $script:ModuleRoot 'Templates\report.html'))
    $html = $template.Replace('__AD_DATA__', $data.Replace('</', '<\/'))
    $tmp = "$OutFile.tmp"
    [IO.File]::WriteAllText($tmp, $html, $script:Utf8NoBom)
    Move-Item -LiteralPath $tmp -Destination $OutFile -Force
    Get-Item -LiteralPath $OutFile
}

function Get-ADChangeHistory {
    <#
    .SYNOPSIS  Query recorded changes from the console.
    .EXAMPLE   Get-ADChangeHistory -Identity 'Domain Admins' -Days 7
    .EXAMPLE   Get-ADChangeHistory -MinSeverity High -Days 1 | Format-Table T,Sev,Type,Cls,Name,ODc
    #>
    [CmdletBinding()]
    param([string]$Identity, [int]$Days = 7, [ValidateSet('Info', 'Low', 'Medium', 'High', 'Critical')][string]$MinSeverity = 'Info', [string]$ConfigPath)
    $cfg = if ($ConfigPath) { Get-TrackerConfig -ConfigPath $ConfigPath } else { Get-TrackerConfig }
    $to = (Get-Date).ToUniversalTime(); $from = $to.AddDays(-$Days)
    $json = Get-JsonLinesRaw -Directory $cfg.Paths.Changes -From $from -To $to -Max 1000000
    $min = $script:SevRank[$MinSeverity]
    foreach ($c in ($json | ConvertFrom-Json)) {
        if ($script:SevRank[$c.Sev] -lt $min) { continue }
        if ($Identity -and -not ("$($c.Name)|$($c.Dn)|$($c.OldDn)|$($c.Guid)|$($c.Sid)" -like "*$Identity*")) { continue }
        $c.PSObject.TypeNames.Insert(0, 'ADChangeTracker.Change')
        $c
    }
}

function Open-ADChangeReport {
    [CmdletBinding()] param([string]$ConfigPath)
    $cfg = if ($ConfigPath) { Get-TrackerConfig -ConfigPath $ConfigPath } else { Get-TrackerConfig }
    Invoke-Item (Join-Path $cfg.Paths.Reports 'index.html')
}

#endregion

#region ---------------------------------------------------------------- readiness, auditing, install

function Test-ADAuditReadiness {
    <#
    .SYNOPSIS  Checks every prerequisite (audit policy, SACLs, log sizes, permissions, remote access) and reports Pass/Warn/Fail.
    #>
    [CmdletBinding()]
    param([string]$ConfigPath)
    $cfg = if ($ConfigPath) { Get-TrackerConfig -ConfigPath $ConfigPath } else { Get-TrackerConfig }
    $res = New-Object 'System.Collections.Generic.List[object]'
    $add = { param($check, $target, $status, $detail) $res.Add([pscustomobject]@{ Status = $status; Check = $check; Target = $target; Detail = $detail }) }
    try { Import-Module ActiveDirectory -ErrorAction Stop -Verbose:$false; & $add 'ActiveDirectory module' $env:COMPUTERNAME 'Pass' '' }
    catch { & $add 'ActiveDirectory module' $env:COMPUTERNAME 'Fail' 'Install RSAT: Add-WindowsCapability -Online -Name Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0'; return $res }

    $domain = Get-ADDomain
    $dc = if ($cfg.Server) { $cfg.Server } else { $domain.PDCEmulator }
    $root = $null
    try { $root = Get-ADRootDSE -Server $dc -ErrorAction Stop; & $add 'LDAP to tracking DC' $dc 'Pass' "highestCommittedUSN $($root.highestCommittedUSN)" }
    catch { & $add 'LDAP to tracking DC' $dc 'Fail' $_.Exception.Message; return $res }
    $cfgNC = [string]$root.configurationNamingContext

    try {
        $rb = Get-ADOptionalFeature -Filter "Name -eq 'Recycle Bin Feature'" -Server $dc
        if (@($rb.EnabledScopes).Count) { & $add 'AD Recycle Bin' $domain.DNSRoot 'Pass' 'Enabled' } else { & $add 'AD Recycle Bin' $domain.DNSRoot 'Warn' 'Disabled: deleted objects keep few attributes. Enable-ADOptionalFeature "Recycle Bin Feature" (irreversible).' }
    } catch { & $add 'AD Recycle Bin' $domain.DNSRoot 'Unknown' $_.Exception.Message }
    try {
        Get-ADObject -SearchBase "CN=Deleted Objects,$($domain.DistinguishedName)" -SearchScope OneLevel -IncludeDeletedObjects -LDAPFilter '(isDeleted=TRUE)' -ResultSetSize 1 -Server $dc -ErrorAction Stop | Out-Null
        & $add 'Read Deleted Objects container' $domain.DNSRoot 'Pass' ''
    } catch { & $add 'Read Deleted Objects container' $domain.DNSRoot 'Fail' "$($_.Exception.Message) - delegate List Contents/Read Property on CN=Deleted Objects (dsacls /takeownership then /G)." }
    try { Get-ADReplicationAttributeMetadata -Object $domain.DistinguishedName -Server $dc -Properties whenCreated -ErrorAction Stop | Out-Null; & $add 'Replication metadata (origin DC)' $dc 'Pass' '' }
    catch { & $add 'Replication metadata (origin DC)' $dc 'Fail' $_.Exception.Message }

    $saclTargets = @($domain.DistinguishedName, "CN=Sites,$cfgNC", "CN=Directory Service,CN=Windows NT,CN=Services,$cfgNC", "CN=Partitions,$cfgNC")
    foreach ($t in $saclTargets) {
        try {
            $de = New-Object DirectoryServices.DirectoryEntry("LDAP://$dc/$t")
            $de.psbase.Options.SecurityMasks = [DirectoryServices.SecurityMasks]::Sacl
            $de.psbase.RefreshCache(@('nTSecurityDescriptor'))
            $rules = @($de.psbase.ObjectSecurity.GetAuditRules($true, $true, [Security.Principal.SecurityIdentifier]))
            $ok = @($rules | Where-Object {
                ($_.AuditFlags -band [Security.AccessControl.AuditFlags]::Success) -and
                ($_.IdentityReference.Value -in 'S-1-1-0', 'S-1-5-11') -and
                (($_.ActiveDirectoryRights -band [DirectoryServices.ActiveDirectoryRights]::WriteProperty) -or ($_.ActiveDirectoryRights -band [DirectoryServices.ActiveDirectoryRights]::GenericAll)) -and
                ($_.InheritanceType -in 'All', 'Descendents') -and (-not $_.ObjectType -or $_.ObjectType -eq [guid]::Empty)
            }).Count -gt 0
            if ($ok) { & $add 'SACL (audit Write for Everyone/Auth Users, inherited)' $t 'Pass' "$($rules.Count) audit rule(s)" }
            else { & $add 'SACL (audit Write for Everyone/Auth Users, inherited)' $t 'Fail' 'No inheritable Success/WriteProperty audit rule - 5136 events will be missing. Run Enable-ADChangeAuditing.' }
        } catch { & $add 'SACL (audit Write for Everyone/Auth Users, inherited)' $t 'Unknown' "Cannot read SACL (needs 'Manage auditing and security log'): $($_.Exception.Message)" }
    }

    $subcats = [ordered]@{
        'Directory Service Changes'   = '{0CCE923C-69AE-11D9-BED3-505054503030}'
        'User Account Management'     = '{0CCE9235-69AE-11D9-BED3-505054503030}'
        'Security Group Management'   = '{0CCE9237-69AE-11D9-BED3-505054503030}'
        'Computer Account Management' = '{0CCE9236-69AE-11D9-BED3-505054503030}'
    }
    foreach ($h in (Get-EventSourceDc $cfg)) {
        try {
            $log = Get-WinEvent -ListLog Security -ComputerName $h -ErrorAction Stop
            $gb = [math]::Round($log.MaximumSizeInBytes / 1GB, 2)
            if ($log.MaximumSizeInBytes -ge 1GB) { & $add 'Security log size' $h 'Pass' "$gb GB" } else { & $add 'Security log size' $h 'Warn' "$gb GB - raise to at least 1-4 GB so events are not overwritten between polls" }
        } catch { & $add 'Remote Security log access' $h 'Fail' "$($_.Exception.Message) - add the account to 'Event Log Readers' and allow 'Remote Event Log Management' through the firewall." ; continue }
        try {
            $null = Get-WinEvent -ComputerName $h -LogName Security -FilterXPath '*[System[EventID=5136 and TimeCreated[timediff(@SystemTime) <= 604800000]]]' -MaxEvents 1 -ErrorAction Stop
            & $add 'Event 5136 seen in last 7 days' $h 'Pass' 'Directory Service Changes auditing is producing events'
        } catch { & $add 'Event 5136 seen in last 7 days' $h 'Warn' "None found - 'Audit Directory Service Changes' may be off, or SACLs missing." }
        try {
            $ap = Invoke-Command -ComputerName $h -ErrorAction Stop -ScriptBlock {
                param($c) foreach ($k in $c.Keys) { $r = auditpol /get /subcategory:"$($c[$k])" /r | ConvertFrom-Csv; [pscustomobject]@{ Name = $k; Setting = $r.'Inclusion Setting' } }
            } -ArgumentList $subcats
            foreach ($a in $ap) {
                $st = if ($a.Setting -match 'Success') { 'Pass' } else { 'Fail' }
                & $add "Audit policy: $($a.Name)" $h $st $a.Setting
            }
        } catch { & $add 'Audit policy (auditpol via WinRM)' $h 'Unknown' "WinRM not available: $($_.Exception.Message)" }
        if ($cfg.Netlogon.Enabled) {
            if (Test-Path -LiteralPath "\\$h\admin$\debug\netlogon.log") { & $add 'netlogon.log readable' $h 'Pass' '' }
            else { & $add 'netlogon.log readable' $h 'Warn' 'Cannot read \\DC\admin$\debug\netlogon.log; unmapped-subnet detection disabled for this DC.' }
        }
    }
    try { Get-ADReplicationPartnerMetadata -Target $dc -ErrorAction Stop | Out-Null; & $add 'Replication partner metadata' $dc 'Pass' '' }
    catch { & $add 'Replication partner metadata' $dc 'Fail' $_.Exception.Message }
    try { $f = Join-Path $cfg.Paths.Reports '.write-test'; Set-Content -LiteralPath $f -Value 1; Remove-Item -LiteralPath $f; & $add 'Report folder writable' $cfg.Paths.Reports 'Pass' '' }
    catch { & $add 'Report folder writable' $cfg.Paths.Reports 'Fail' $_.Exception.Message }
    $res
}

function Enable-ADChangeAuditing {
    <#
    .SYNOPSIS  Adds inheritable Success audit (SACL) entries for Everyone on the domain root and key Configuration containers.
    .DESCRIPTION
        This is the only command in the module that WRITES to Active Directory. It requires confirmation.
        It does not configure the Advanced Audit Policy - do that in a GPO linked to the Domain Controllers OU:
          Computer Configuration > Policies > Windows Settings > Security Settings > Advanced Audit Policy Configuration >
            DS Access: Audit Directory Service Changes = Success
            Account Management: User / Computer / Security Group Account Management = Success
          Security Options: "Audit: Force audit policy subcategory settings ... to override ..." = Enabled
          Event Log: Maximum security log size >= 1 GB (4 GB recommended on busy DCs)
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([string[]]$DistinguishedName, [string]$Server)
    Import-Module ActiveDirectory -ErrorAction Stop -Verbose:$false
    $domain = Get-ADDomain
    if (-not $Server) { $Server = $domain.PDCEmulator }
    $cfgNC = (Get-ADRootDSE -Server $Server).configurationNamingContext
    if (-not $DistinguishedName) {
        $DistinguishedName = @($domain.DistinguishedName, "CN=Sites,$cfgNC", "CN=Directory Service,CN=Windows NT,CN=Services,$cfgNC", "CN=Partitions,$cfgNC")
    }
    $rights = [DirectoryServices.ActiveDirectoryRights]'WriteProperty, CreateChild, DeleteChild, Delete, DeleteTree, WriteDacl, WriteOwner, Self'
    $rule = New-Object DirectoryServices.ActiveDirectoryAuditRule(
        [Security.Principal.SecurityIdentifier]'S-1-1-0', $rights, [Security.AccessControl.AuditFlags]::Success,
        [DirectoryServices.ActiveDirectorySecurityInheritance]::All)
    foreach ($dn in $DistinguishedName) {
        if ($PSCmdlet.ShouldProcess($dn, 'Add inheritable Success audit rule for Everyone (write/create/delete/permissions)')) {
            $de = New-Object DirectoryServices.DirectoryEntry("LDAP://$Server/$dn")
            $de.psbase.Options.SecurityMasks = [DirectoryServices.SecurityMasks]::Sacl
            $de.psbase.RefreshCache(@('nTSecurityDescriptor'))
            $de.psbase.ObjectSecurity.AddAuditRule($rule)
            $de.psbase.CommitChanges()
            Write-Host "SACL updated: $dn" -ForegroundColor Green
        }
    }
}

function Install-ADChangeTracker {
    <#
    .SYNOPSIS  Registers the scheduled task that runs a collection every N minutes, then runs the first (baseline) collection.
    .EXAMPLE   Install-ADChangeTracker -GmsaAccount 'CONTOSO\svc-adtrack$' -IntervalMinutes 5      # production (run elevated)
    .EXAMPLE   Install-ADChangeTracker                                                              # lab: runs as you while logged on
    #>
    [CmdletBinding(SupportsShouldProcess, DefaultParameterSetName = 'Interactive')]
    param(
        [ValidateRange(1, 1440)][int]$IntervalMinutes = 5,
        [Parameter(ParameterSetName = 'Gmsa', Mandatory)][string]$GmsaAccount,
        [Parameter(ParameterSetName = 'Credential', Mandatory)][pscredential]$Credential,
        [string]$TaskName = 'AD Change Tracker',
        [switch]$SkipInitialRun
    )
    $cfgPath = Join-Path $script:ModuleRoot 'Config\settings.json'
    $cfg = Get-TrackerConfig
    $json = Get-Content -LiteralPath $cfgPath -Raw | ConvertFrom-Json
    $json.RootPath = $cfg.Paths.Root            # pin the path so a service account uses the same folder
    $json.IntervalMinutes = $IntervalMinutes
    [IO.File]::WriteAllText($cfgPath, ($json | ConvertTo-Json -Depth 10), $script:Utf8NoBom)

    $exe = (Get-Command pwsh.exe -ErrorAction SilentlyContinue).Source
    if (-not $exe) { $exe = Join-Path $PSHOME 'powershell.exe'; if (-not (Test-Path $exe)) { $exe = 'powershell.exe' } }
    $runner = Join-Path $script:ModuleRoot 'Invoke-ADChangeTracker.ps1'
    $action = New-ScheduledTaskAction -Execute $exe -WorkingDirectory $script:ModuleRoot `
        -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$runner`""
    $trigger = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
    $set = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Hours 1) -StartWhenAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries

    if ($PSCmdlet.ShouldProcess($TaskName, "Register scheduled task (every $IntervalMinutes min)")) {
        switch ($PSCmdlet.ParameterSetName) {
            'Gmsa' {
                $pr = New-ScheduledTaskPrincipal -UserId $GmsaAccount -LogonType Password -RunLevel Limited
                Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $set -Principal $pr -Force | Out-Null
            }
            'Credential' {
                Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $set -RunLevel Limited `
                    -User $Credential.UserName -Password $Credential.GetNetworkCredential().Password -Force | Out-Null
            }
            default {
                $pr = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Limited
                Register-ScheduledTask -TaskName $TaskName -Action $action -Trigger $trigger -Settings $set -Principal $pr -Force | Out-Null
                Write-Warning 'Task runs only while you are logged on (lab mode). Use -GmsaAccount for production.'
            }
        }
        Write-Host "Scheduled task '$TaskName' registered: every $IntervalMinutes minute(s)." -ForegroundColor Green
    }
    if (-not $SkipInitialRun) {
        Write-Host 'Running initial baseline collection...' -ForegroundColor Cyan
        Invoke-ADChangeCollection
        Write-Host "Report: $(Join-Path $cfg.Paths.Reports 'index.html')" -ForegroundColor Green
    }
}

function Uninstall-ADChangeTracker {
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([string]$TaskName = 'AD Change Tracker')
    if ($PSCmdlet.ShouldProcess($TaskName, 'Unregister scheduled task (data and reports are kept)')) {
        Unregister-ScheduledTask -TaskName $TaskName -Confirm:$false
    }
}

#endregion

Export-ModuleMember -Function Invoke-ADChangeCollection, New-ADChangeReport, Get-ADChangeHistory, Open-ADChangeReport,
    Get-ADSiteTopology, Get-ADReplicationHealth, Test-ADAuditReadiness, Enable-ADChangeAuditing,
    Install-ADChangeTracker, Uninstall-ADChangeTracker, Get-TrackerConfig

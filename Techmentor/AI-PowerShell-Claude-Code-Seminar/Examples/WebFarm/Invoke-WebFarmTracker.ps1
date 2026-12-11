<#
  Invoke-WebFarmTracker.ps1 - IIS web farm change tracker, drift detector and compliance / health checker.
  Same model as the AD Realtime tracker, applied to IIS:
    WHAT   each run snapshots every node (server settings, app pools, sites, bindings, apps/vdirs, effective
           web.config settings, and a SHA-256 inventory of the site content). The snapshot is diffed against
           the previous run, giving before/after values and line diffs for text files.
    WHEN   file LastWriteTime and the time of the matching audit event.
    WHO    Microsoft-IIS-Configuration/Operational (config changes) and Security 4663 (file writes/deletes
           under the site roots), matched by object and time; fixes made by this script are attributed to
           the operator who ran them.
    DRIFT  every node is compared with the approved golden baseline, and with the other nodes.
    PUSHES changes inside a declared release window are "planned"; everything else is flagged "unplanned".
    CHECKS security / health rules with optional, logged remediation (-Fix, supports -WhatIf).
  Read-only on the servers except -Fix.

  Usage:
    .\Invoke-WebFarmTracker.ps1                          one collection cycle + report (Reports\webfarm.html)
    .\Invoke-WebFarmTracker.ps1 -InstallTask             scheduled task 'Web Farm Tracker' every N minutes
    .\Invoke-WebFarmTracker.ps1 -ApproveBaseline         make the current state of -From (default first node) the golden baseline
    .\Invoke-WebFarmTracker.ps1 -BeginRelease 'R2026.12.14' -ChangeId CHG0010001 [-ReleaseMinutes 120]   open a release window for an approved change
    .\Invoke-WebFarmTracker.ps1 -EndRelease              close the open release window
    .\Invoke-WebFarmTracker.ps1 -Fix -ChangeId CHG0010001       apply the fixes listed on an approved change (-WhatIf previews without one)
  Change control (ChangeControl.psm1, Config\settings.json ChangeControl): with Enforce on, -Fix and -BeginRelease
  only run for an approved change inside its window, and the results are written back to the change.
    .\Invoke-WebFarmTracker.ps1 -ListRules
#>
[CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
param(
  [string[]]$Servers,
  [switch]$InstallTask, [int]$IntervalMinutes = 0,
  [switch]$ApproveBaseline, [string]$From,
  [string]$BeginRelease, [int]$ReleaseMinutes = 120, [switch]$EndRelease,
  [switch]$Fix, [string[]]$RuleId, [string[]]$Target, [string]$Server, [string]$ChangeId, [string]$Actor,
  [switch]$ListRules, [switch]$NoReport, [switch]$Json
)
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$Dirs = @{ Data = Join-Path $Root 'Data'; Rep = Join-Path $Root 'Reports'; Log = Join-Path $Root 'Logs'; Cfg = Join-Path $Root 'Config' }
foreach ($d in $Dirs.Values) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null } }
foreach ($d in 'snapshots', 'changes', 'events') { $p = Join-Path $Dirs.Data $d; if (-not (Test-Path $p)) { New-Item -ItemType Directory -Path $p | Out-Null } }
$LogFile = Join-Path $Dirs.Log ('webfarm-{0:yyyy-MM}.log' -f (Get-Date))
function Write-Log($m, $lvl = 'INFO') { "{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}" -f (Get-Date), $lvl, $m | Add-Content $LogFile }
function NowUtc { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
function Read-JsonFile($p, $default) { if (Test-Path $p) { try { return Get-Content $p -Raw | ConvertFrom-Json -AsHashtable -DateKind String } catch { Write-Log "Cannot parse $p : $($_.Exception.Message)" 'WARN' } }; return $default }
function Write-JsonFile($p, $o, $depth = 12) { [IO.File]::WriteAllText($p, (ConvertTo-Json -InputObject $o -Depth $depth), [Text.UTF8Encoding]::new($false)) }
function Add-Jsonl($p, $o) { [IO.File]::AppendAllText($p, (ConvertTo-Json -InputObject $o -Depth 10 -Compress) + "`n", [Text.UTF8Encoding]::new($false)) }
function Read-Jsonl($dir, [datetime]$sinceUtc) {
  $out = [Collections.Generic.List[object]]::new()
  foreach ($f in Get-ChildItem $dir -Filter '*.jsonl' -ErrorAction SilentlyContinue | Where-Object { $_.BaseName -ge $sinceUtc.ToString('yyyy-MM-dd') } | Sort-Object Name) {
    foreach ($line in [IO.File]::ReadAllLines($f.FullName)) { if ($line.Trim()) { try { $out.Add(($line | ConvertFrom-Json -AsHashtable -DateKind String)) } catch {} } }
  }
  $out
}
$Me = [Security.Principal.WindowsIdentity]::GetCurrent().Name
if ($Actor) { $Me = "$Actor (via console, run as $Me)" }
Import-Module (Join-Path $PSScriptRoot 'ChangeControl.psm1') -Force
$CC = Get-CcConfig
function Assert-Change([string]$what) {
  if (-not $CC.Enforce -and -not $ChangeId) { return $null }
  if (-not $ChangeId) { throw "Change control: $what needs -ChangeId of an approved change (raise one on the Change Control site). Settings: ChangeControl.Enforce." }
  $t = Test-CcCanImplement $ChangeId
  if (-not $t.Ok) { throw "Change control: $($t.Reason)" }
  $t.Change
}

# ---------------------------------------------------------------- settings
$CfgPath = Join-Path $Dirs.Cfg 'settings.json'
if (-not (Test-Path $CfgPath)) {
  Write-JsonFile $CfgPath ([ordered]@{
    Servers = @('lab00-dc'); IntervalMinutes = 5; RetentionDays = 90; ReportDays = 14
    MaxFilesPerPath = 5000; MaxTextKB = 64
    TextExtensions = @('.config', '.html', '.htm', '.css', '.js', '.json', '.xml', '.txt', '.svg', '.md', '.cshtml', '.aspx', '.asax', '.ps1')
    ExecutableExtensions = @('.dll', '.exe', '.aspx', '.ashx', '.asmx', '.asax', '.cshtml', '.vbhtml', '.php', '.ps1', '.bat', '.cmd', '.vbs', '.jsp')
    ExcludePatterns = @('\\logs?\\', '\.log$', '\.tmp$', '~$', '\\App_Data\\.*\.ldf$')
    ComplianceExcludeSites = @('Default Web Site')
    CertWarnDays = 30; LookbackHours = 24; WhoWindowMinutes = 20
  })
}
$Cfg = Read-JsonFile $CfgPath @{}
$defaults = @{ FarmLocation = @{ Name = 'claude.lab web farm (Azure Central US)'; Lat = 41.59; Lon = -93.62 }; TrafficDays = 7; MaxReportRequests = 20000
  SuspiciousPathPattern = '(?i)(wp-(login|admin|content)|xmlrpc\.php|\.env\b|\.git/|phpmyadmin|/cgi-bin/|etc/passwd|\.\./|%2e%2e|/admin\b|\.(php|asp|jsp|bak|sql|old)$|union.+select|select.+from|<script|/actuator|/vendor/|/\.aws|/server-status|/owa/|/autodiscover)'
  ScannerUserAgentPattern = '(?i)(sqlmap|nikto|masscan|zgrab|nmap|wpscan|nuclei|dirbuster|gobuster|acunetix|nessus|openvas|fuzz)' }
foreach ($k in $defaults.Keys) { if (-not $Cfg.ContainsKey($k)) { $Cfg[$k] = $defaults[$k] } }
if (-not $Servers) { $Servers = @($Cfg.Servers) }
if (-not $IntervalMinutes) { $IntervalMinutes = [int]$Cfg.IntervalMinutes }
$P = @{
  Golden = Join-Path $Dirs.Data 'golden.json'; Releases = Join-Path $Dirs.Data 'releases.json'; State = Join-Path $Dirs.Data 'state.json'
  Latest = Join-Path $Dirs.Data 'latest.json'; Status = Join-Path $Dirs.Data 'status.json'; Remediation = Join-Path $Dirs.Data 'remediation.jsonl'
  Changes = Join-Path $Dirs.Data 'changes'; Events = Join-Path $Dirs.Data 'events'; Snapshots = Join-Path $Dirs.Data 'snapshots'
  Report = Join-Path $Dirs.Rep 'webfarm.html'
}

if ($InstallTask) {
  $exe = (Get-Command pwsh.exe -ErrorAction SilentlyContinue).Source; if (-not $exe) { throw 'PowerShell 7 (pwsh.exe) is required.' }
  $act = New-ScheduledTaskAction -Execute $exe -WorkingDirectory $Root -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
  $set = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -StartWhenAvailable
  $pr = New-ScheduledTaskPrincipal -UserId $Me -LogonType Interactive -RunLevel Highest
  Register-ScheduledTask -TaskName 'Web Farm Tracker' -Action $act -Trigger $trg -Settings $set -Principal $pr -Force | Out-Null
  "Scheduled task 'Web Farm Tracker' registered: every $IntervalMinutes min (runs while you are logged on)."
  return
}

# ---------------------------------------------------------------- collector (runs ON each IIS node, Windows PowerShell 5.1 compatible)
$Collector = {
  param([hashtable]$PrevHashes, [hashtable]$EvState, [int]$MaxFiles, [int]$MaxTextKB, [string[]]$TextExt, [string[]]$Exclude, [int]$LookbackHours)
  $ErrorActionPreference = 'Stop'
  $warn = New-Object System.Collections.Generic.List[string]
  function U($d) { if ($d) { ([datetime]$d).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') } else { $null } }
  function EnumName($el, $attr) { try { $a = $el.GetAttribute($attr); $v = $a.Value; $ev = @($a.Schema.GetEnumValues() | Where-Object { $_.Value -eq $v }); if ($ev.Count) { return $ev[0].Name }; return "$v" } catch { return $null } }
  function Headers($cfg) { try { @($cfg.GetSection('system.webServer/httpProtocol').GetCollection('customHeaders') | ForEach-Object { "$($_['name'])=$($_['value'])" } | Sort-Object) } catch { @() } }
  Add-Type -Path "$env:windir\System32\inetsrv\Microsoft.Web.Administration.dll"
  $sm = New-Object Microsoft.Web.Administration.ServerManager
  $ah = $sm.GetApplicationHostConfiguration()
  $os = Get-CimInstance Win32_OperatingSystem
  $build = [int]$os.BuildNumber

  # ---- server-level settings
  $srvHeaders = Headers $ah
  $removeServer = $false; try { $removeServer = [bool]$ah.GetSection('system.webServer/security/requestFiltering')['removeServerHeader'] } catch {}
  $tls = @{}
  foreach ($v in 'SSL 3.0', 'TLS 1.0', 'TLS 1.1') {
    $k = "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\$v\Server"; $val = $null
    if (Test-Path $k) { $pp = Get-ItemProperty $k -ErrorAction SilentlyContinue; if ($pp -and $null -ne $pp.Enabled) { $val = [int]$pp.Enabled } }
    $defaultOff = ($v -eq 'SSL 3.0') -or ($build -ge 26100)
    $tls[$v] = if ($val -eq 0) { 'Disabled' } elseif ($null -ne $val) { 'Enabled' } elseif ($defaultOff) { 'Disabled (OS default)' } else { 'Enabled (OS default)' }
  }
  $feat = @(Get-WindowsFeature 'Web-*' | Where-Object Installed | ForEach-Object Name | Sort-Object)
  $cfgLog = Get-WinEvent -ListLog 'Microsoft-IIS-Configuration/Operational' -ErrorAction SilentlyContinue
  $svc = @{}; foreach ($n in 'W3SVC', 'WAS') { $s = Get-Service $n -ErrorAction SilentlyContinue; $svc[$n] = if ($s) { "$($s.Status)" } else { 'Missing' } }
  $iis = (Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\InetStp' -ErrorAction SilentlyContinue).VersionString
  $server = [ordered]@{
    IISVersion = $iis; OS = $os.Caption; W3SVC = $svc.W3SVC; WAS = $svc.WAS
    ServerHeaders = ($srvHeaders -join '; '); XPoweredBy = [bool]($srvHeaders -match '^X-Powered-By='); RemoveServerHeader = $removeServer
    DirectoryBrowse = [bool]$ah.GetSection('system.webServer/directoryBrowse')['enabled']
    Ssl30 = $tls['SSL 3.0']; Tls10 = $tls['TLS 1.0']; Tls11 = $tls['TLS 1.1']
    WebDAV = ($feat -contains 'Web-DAV-Publishing'); ConfigAuditLog = [bool]($cfgLog -and $cfgLog.IsEnabled)
    Features = ($feat -join ', ')
    MimeMaps = $(try { $mm = @($ah.GetSection('system.webServer/staticContent').GetCollection() | ForEach-Object { "$($_['fileExtension'])=$($_['mimeType'])" } | Sort-Object); $h = [BitConverter]::ToString([Security.Cryptography.SHA256]::Create().ComputeHash([Text.Encoding]::UTF8.GetBytes(($mm -join "`n")))).Replace('-', '').Substring(0, 12); "$($mm.Count) types; sha $h; risky: $((@($mm | Where-Object { $_ -match '^\.(bak|config|old|sql|ps1|log|mdb)=' }) -join ', '))" } catch { $null })
  }

  # ---- app pools
  $pools = foreach ($p in $sm.ApplicationPools) {
    $st = try { "$($p.State)" } catch { 'Unknown' }
    [ordered]@{ Name = $p.Name; State = $st; Runtime = $p.ManagedRuntimeVersion; Pipeline = "$($p.ManagedPipelineMode)"; Identity = "$($p.ProcessModel.IdentityType)"
      User = $p.ProcessModel.UserName; Enable32Bit = [bool]$p.Enable32BitAppOnWin64; StartMode = "$($p.StartMode)"; AutoStart = [bool]$p.AutoStart
      RapidFail = [bool]$p.Failure.RapidFailProtection; IdleTimeoutMin = [int]$p.ProcessModel.IdleTimeout.TotalMinutes
      RecycleMin = [int]$p.Recycling.PeriodicRestart.Time.TotalMinutes; QueueLength = [int]$p.QueueLength; MaxProcesses = [int]$p.ProcessModel.MaxProcesses }
  }

  # ---- sites, effective settings, content inventory
  $content = New-Object System.Collections.Generic.List[object]
  $certHashes = @{}
  $roots = New-Object System.Collections.Generic.List[string]
  $sites = foreach ($s in $sm.Sites) {
    $st = try { "$($s.State)" } catch { 'Unknown' }
    $binds = foreach ($b in $s.Bindings) {
      $h = $null; if ($b.CertificateHash) { $h = ($b.CertificateHash | ForEach-Object { $_.ToString('X2') }) -join ''; $certHashes[$h] = "$($b.CertificateStoreName)" }
      $flags = try { [int]$b.SslFlags } catch { 0 }
      [ordered]@{ Protocol = $b.Protocol; Info = $b.BindingInformation; Host = $b.Host; Port = $(if ($b.EndPoint) { $b.EndPoint.Port } else { $null }); Cert = $h; Sni = [bool]($flags -band 1) }
    }
    $wc = $sm.GetWebConfiguration($s.Name, '/')
    $sec = { param($n) try { $wc.GetSection($n) } catch { $null } }
    $anon = & $sec 'system.webServer/security/authentication/anonymousAuthentication'
    $win = & $sec 'system.webServer/security/authentication/windowsAuthentication'
    $basic = & $sec 'system.webServer/security/authentication/basicAuthentication'
    $he = & $sec 'system.webServer/httpErrors'
    $rl = & $sec 'system.webServer/security/requestFiltering'
    $settings = [ordered]@{
      AnonymousAuth = $(if ($anon) { [bool]$anon['enabled'] }); WindowsAuth = $(if ($win) { [bool]$win['enabled'] }); BasicAuth = $(if ($basic) { [bool]$basic['enabled'] })
      DirectoryBrowse = [bool]$wc.GetSection('system.webServer/directoryBrowse')['enabled']
      ErrorMode = $(if ($he) { EnumName $he 'errorMode' })
      Headers = ((Headers $wc) -join '; ')
      MaxRequestBytes = $(if ($rl) { try { [int64]$rl.GetChildElement('requestLimits')['maxAllowedContentLength'] } catch { $null } })
      DefaultDocs = $(try { (@($wc.GetSection('system.webServer/defaultDocument').GetCollection('files') | ForEach-Object { $_['value'] }) -join ', ') } catch { $null })
      ClientCache = $(try { $cc = $wc.GetSection('system.webServer/staticContent').GetChildElement('clientCache'); "$(EnumName $cc 'cacheControlMode') $($cc['cacheControlMaxAge'])" } catch { $null })
    }
    $apps = foreach ($a in $s.Applications) {
      $vd = foreach ($v in $a.VirtualDirectories) {
        $phys = [Environment]::ExpandEnvironmentVariables($v.PhysicalPath)
        $base = ($a.Path.TrimEnd('/') + '/' + $v.Path.Trim('/')).TrimEnd('/')
        [ordered]@{ Path = $v.Path; Phys = $phys; Base = $base }
      }
      [ordered]@{ Path = $a.Path; Pool = $a.ApplicationPoolName; VDirs = @($vd) }
    }
    # content
    foreach ($a in $apps) {
      foreach ($v in $a.VDirs) {
        if (-not (Test-Path -LiteralPath $v.Phys)) { $warn.Add("$($s.Name): physical path missing: $($v.Phys)"); continue }
        $roots.Add($v.Phys.TrimEnd('\') + '\')
        $files = @(Get-ChildItem -LiteralPath $v.Phys -Recurse -File -Force -ErrorAction SilentlyContinue | Where-Object { $fn = $_.FullName; -not @($Exclude | Where-Object { $fn -match $_ }).Count })
        if ($files.Count -gt $MaxFiles) { $warn.Add("$($s.Name)$($v.Base): $($files.Count) files, only the first $MaxFiles inventoried"); $files = $files | Select-Object -First $MaxFiles }
        $sha = [Security.Cryptography.SHA256]::Create()
        foreach ($f in $files) {
          $rel = $f.FullName.Substring($v.Phys.TrimEnd('\').Length + 1).Replace('\', '/')
          $key = "$($v.Base)/$rel"
          $hash = $null
          try { $fs = [IO.File]::Open($f.FullName, 'Open', 'Read', 'ReadWrite'); try { $hash = [BitConverter]::ToString($sha.ComputeHash($fs)).Replace('-', '') } finally { $fs.Dispose() } } catch { $hash = 'UNREADABLE'; $warn.Add("Cannot read $($f.FullName)") }
          $text = $null
          $pk = "$($s.Name)|$key"
          if ($TextExt -contains $f.Extension.ToLower() -and $f.Length -le ($MaxTextKB * 1KB) -and $PrevHashes[$pk] -ne $hash) { try { $text = [IO.File]::ReadAllText($f.FullName) } catch {} }
          $content.Add([ordered]@{ Site = $s.Name; Key = $key; Phys = $f.FullName; Size = $f.Length; Hash = $hash; MTime = (U $f.LastWriteTime); Text = $text })
        }
      }
    }
    [ordered]@{ Name = $s.Name; Id = $s.Id; State = $st; AutoStart = [bool]$s.ServerAutoStart; Bindings = @($binds); Apps = @($apps)
      LogEnabled = [bool]$s.LogFile.Enabled; LogDir = $s.LogFile.Directory; Settings = $settings }
  }

  # ---- certificates bound to sites
  $certs = foreach ($h in $certHashes.Keys) {
    $store = if ($certHashes[$h]) { $certHashes[$h] } else { 'My' }
    $c = Get-Item "Cert:\LocalMachine\$store\$h" -ErrorAction SilentlyContinue
    if ($c) { [ordered]@{ Thumb = $h; Subject = $c.Subject; Issuer = $c.Issuer; NotAfter = (U $c.NotAfter); SelfSigned = ($c.Subject -eq $c.Issuer); Names = (@($c.DnsNameList | ForEach-Object Unicode) -join ', ') } }
    else { [ordered]@{ Thumb = $h; Missing = $true } }
  }

  # ---- per-node HTTP(S) probes (by host header against 127.0.0.1, so each node is tested directly)
  if (-not ('WfTrust' -as [type])) { Add-Type -TypeDefinition 'public static class WfTrust { public static bool Ok(object s, System.Security.Cryptography.X509Certificates.X509Certificate c, System.Security.Cryptography.X509Certificates.X509Chain ch, System.Net.Security.SslPolicyErrors e) { return true; } }' }
  $prevCb = [Net.ServicePointManager]::ServerCertificateValidationCallback
  [Net.ServicePointManager]::ServerCertificateValidationCallback = [Delegate]::CreateDelegate([Net.Security.RemoteCertificateValidationCallback], [WfTrust].GetMethod('Ok'))
  $probes = New-Object System.Collections.Generic.List[object]
  $sha2 = [Security.Cryptography.SHA256]::Create()
  foreach ($s in $sites) {
    $seen = @{}
    foreach ($b in $s.Bindings) {
      if ($b.Protocol -notin 'http', 'https') { continue }
      $hn = if ($b.Host) { $b.Host } else { 'localhost' }
      $k = "$($b.Protocol)|$hn"; if ($seen[$k]) { continue }; $seen[$k] = 1
      $url = "$($b.Protocol)://127.0.0.1:$($b.Port)/"
      $pr = [ordered]@{ Site = $s.Name; Url = "$($b.Protocol)://$hn/"; Status = 0; Ms = $null; Hash = $null; Title = $null; Error = $null }
      $sw = [Diagnostics.Stopwatch]::StartNew()
      try {
        $rq = [Net.HttpWebRequest]::Create($url); $rq.Host = $hn; $rq.Timeout = 10000; $rq.AllowAutoRedirect = $false; $rq.UseDefaultCredentials = $true
        try { $rs = $rq.GetResponse() } catch [Net.WebException] { $rs = $_.Exception.Response; if (-not $rs) { throw } }
        $pr.Status = [int]$rs.StatusCode
        $ms = New-Object IO.MemoryStream; $rs.GetResponseStream().CopyTo($ms); $rs.Close()
        $bytes = $ms.ToArray(); $pr.Hash = [BitConverter]::ToString($sha2.ComputeHash($bytes)).Replace('-', '').Substring(0, 16)
        $body = [Text.Encoding]::UTF8.GetString($bytes); if ($body -match '<title>([^<]{1,120})') { $pr.Title = $matches[1] }
      } catch { $pr.Error = ($_.Exception.Message -split "`n")[0] }
      $pr.Ms = [int]$sw.ElapsedMilliseconds
      $probes.Add($pr)
    }
  }
  [Net.ServicePointManager]::ServerCertificateValidationCallback = $prevCb

  # ---- events since the last run (who / health)
  $newState = @{}
  function Read-Ev($log, $base, $key, $max) {
    $last = [int64]("0" + $EvState[$key])
    $xp = if ($last -gt 0) { "*[System[$base and EventRecordID>$last]]" } else { "*[System[$base and TimeCreated[timediff(@SystemTime) <= $($LookbackHours * 3600000)]]]" }
    $evs = @(); try { $evs = @(Get-WinEvent -LogName $log -FilterXPath $xp -MaxEvents $max -ErrorAction Stop) } catch { if ($_.Exception.Message -notmatch 'No events were found') { $warn.Add("Cannot read $log : $(($_.Exception.Message -split "`n")[0])") } }
    $newState[$key] = if ($evs.Count) { [string](($evs | Measure-Object RecordId -Maximum).Maximum) } elseif ($last -gt 0) { [string]$last } else { $null }
    if (-not $newState[$key]) { try { $newest = Get-WinEvent -LogName $log -MaxEvents 1 -ErrorAction Stop; $newState[$key] = [string]$newest.RecordId } catch {} }
    $evs
  }
  function EvData($e) { $d = [ordered]@{}; foreach ($n in ([xml]$e.ToXml()).Event.EventData.Data) { if ($n.Name) { $d[$n.Name] = [string]$n.'#text' } }; $d }
  function Sid2Name($sid) { if (-not $sid) { return $null }; try { (New-Object Security.Principal.SecurityIdentifier($sid)).Translate([Security.Principal.NTAccount]).Value } catch { "$sid" } }
  $cfgEv = foreach ($e in (Read-Ev 'Microsoft-IIS-Configuration/Operational' '(Level>=0)' 'cfg' 2000)) {
    $d = EvData $e
    [ordered]@{ T = (U $e.TimeCreated); Src = 'IIS-Config'; Id = $e.Id; Who = (Sid2Name "$($e.UserId)"); Path = $d['ConfigPath']; Object = $d['EffectiveLocationPath']; Text = (($d.Values | Where-Object { $_ }) -join ' | ').Substring(0, [Math]::Min(600, (($d.Values | Where-Object { $_ }) -join ' | ').Length)) }
  }
  $rootList = @($roots | Sort-Object -Unique)
  $fileEv = foreach ($e in (Read-Ev 'Security' '(EventID=4663)' 'sec' 20000)) {
    $d = EvData $e; $obj = $d['ObjectName']
    if (-not $obj -or -not @($rootList | Where-Object { $obj.StartsWith($_, [StringComparison]::OrdinalIgnoreCase) -or ($obj + '\').Equals($_, [StringComparison]::OrdinalIgnoreCase) }).Count) { continue }
    if ($d['ProcessName'] -match '\\(w3wp|MsMpEng|svchost)\.exe$' -and $d['AccessMask'] -notmatch '0x10000') { continue }
    [ordered]@{ T = (U $e.TimeCreated); Src = 'Security-4663'; Id = 4663; Who = "$($d['SubjectDomainName'])\$($d['SubjectUserName'])"; Path = $obj; Object = $obj; Mask = $d['AccessMask']; Process = $d['ProcessName'] }
  }
  foreach ($k in @($EvState.Keys)) { if ($k -like 'log|*' -and -not $newState.ContainsKey($k)) { $newState[$k] = $EvState[$k] } }
  $wasEv = foreach ($e in (Read-Ev 'System' "Provider[@Name='Microsoft-Windows-WAS' or @Name='WAS' or @Name='Microsoft-Windows-IIS-W3SVC' or @Name='W3SVC' or @Name='Microsoft-Windows-IIS-IISReset']" 'sys' 500)) {
    [ordered]@{ T = (U $e.TimeCreated); Src = $e.ProviderName; Id = $e.Id; Level = "$($e.LevelDisplayName)"; Text = (($e.Message -split "`r?`n")[0]) }
  }

  # ---- inbound requests from the IIS W3C logs (incremental, offset kept per file)
  try { & netsh http flush logbuffer | Out-Null } catch {}
  $reqs = New-Object System.Collections.Generic.List[object]
  foreach ($s in $sites) {
    if (-not $s.LogEnabled) { continue }
    $dir = Join-Path ([Environment]::ExpandEnvironmentVariables($s.LogDir)) "W3SVC$($s.Id)"
    if (-not (Test-Path $dir)) { continue }
    foreach ($lf in @(Get-ChildItem $dir -Filter '*.log' | Where-Object { $_.LastWriteTime -gt (Get-Date).AddHours(-$LookbackHours) } | Sort-Object Name)) {
      $key = "log|$($s.Id)|$($lf.Name)"
      $st = "$($EvState[$key])"; $off = 0; $fields = $null
      if ($st) { $parts = $st -split '\|', 2; $off = [int64]$parts[0]; if ($parts.Count -gt 1) { $fields = $parts[1] -split ' ' } }
      if ($off -gt $lf.Length) { $off = 0 }
      if ($off -eq $lf.Length) { $newState[$key] = $st; continue }
      try {
        $fs = [IO.File]::Open($lf.FullName, 'Open', 'Read', 'ReadWrite'); $null = $fs.Seek($off, 'Begin'); $sr = New-Object IO.StreamReader($fs)
        while ($null -ne ($line = $sr.ReadLine())) {
          if ($line.StartsWith('#Fields:')) { $fields = $line.Substring(8).Trim() -split ' '; continue }
          if ($line.StartsWith('#') -or -not $fields -or $reqs.Count -ge 20000) { continue }
          $p = $line -split ' '; $h = @{}; for ($i = 0; $i -lt [Math]::Min($p.Count, $fields.Count); $i++) { $h[$fields[$i]] = $p[$i] }
          $ip = $h['c-ip']; $xff = $h['X-Forwarded-For']; if ($xff -and $xff -ne '-') { $ip = ($xff -split ',')[0].Trim() }
          $q = $h['cs-uri-query']; $path = $h['cs-uri-stem'] + $(if ($q -and $q -ne '-') { "?$q" } else { '' })
          $reqs.Add([ordered]@{ T = "$($h['date'])T$($h['time'])Z"; Site = $s.Name; Ip = $ip; Method = $h['cs-method']; Path = $path; Status = [int]$h['sc-status']; Ms = [int]$h['time-taken']; UA = ("$($h['cs(User-Agent)'])" -replace '\+', ' '); Host = $h['cs-host'] })
        }
        $newState[$key] = "$($fs.Length)|$($fields -join ' ')"; $sr.Dispose(); $fs.Dispose()
      } catch { $warn.Add("Cannot read $($lf.FullName): $($_.Exception.Message)") }
    }
  }
  $live = @(Get-NetTCPConnection -State Established -ErrorAction SilentlyContinue | Where-Object { $_.LocalPort -in 80, 443 -and $_.RemoteAddress -notin '127.0.0.1', '::1' } | ForEach-Object { [ordered]@{ Remote = "$($_.RemoteAddress)"; RemotePort = $_.RemotePort; Port = $_.LocalPort; State = "$($_.State)" } })

  [pscustomobject][ordered]@{ Host = $env:COMPUTERNAME; Collected = (U (Get-Date)); Server = $server; Requests = $reqs.ToArray(); Live = $live; Pools = @($pools); Sites = @($sites); Content = $content.ToArray()
    Certs = @($certs); Probes = $probes.ToArray(); ConfigEvents = @($cfgEv); FileEvents = @($fileEv); WasEvents = @($wasEv); EvState = $newState; Warnings = $warn.ToArray() }
}

# ---------------------------------------------------------------- compliance / health rules
# Test returns @{ Status = 'Pass'|'Fail'|'Warn'|'NA'; Detail = '...' }. Fix runs on the node (Windows PowerShell 5.1) with ($Target, $Value).
$W = @{ High = 5; Medium = 3; Low = 1 }
function New-CheckResult($s, $d) { @{ Status = $s; Detail = $d } }
$Rules = @(
  @{ Id = 'WF-SEC-01'; Cat = 'Security'; Sev = 'High'; Scope = 'Site'; Title = 'Directory browsing is disabled'
     Why = 'Directory listings expose file names, backups and config files to anyone.'
     Test = { param($n, $s) if ($s.Settings.DirectoryBrowse) { New-CheckResult 'Fail' 'directoryBrowse enabled=true' } else { New-CheckResult 'Pass' 'directoryBrowse enabled=false' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/directoryBrowse' -Name enabled -Value $false } }
  @{ Id = 'WF-SEC-02'; Cat = 'Security'; Sev = 'Medium'; Scope = 'Site'; Title = 'Detailed errors are not sent to remote clients'
     Why = 'Detailed IIS error pages leak physical paths, module names and configuration.'
     Test = { param($n, $s) if ($s.Settings.ErrorMode -eq 'Detailed') { New-CheckResult 'Fail' 'httpErrors errorMode=Detailed' } else { New-CheckResult 'Pass' "httpErrors errorMode=$($s.Settings.ErrorMode)" } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpErrors' -Name errorMode -Value 'DetailedLocalOnly' } }
  @{ Id = 'WF-SEC-03'; Cat = 'Security'; Sev = 'High'; Scope = 'AppPool'; Title = 'App pool does not run as LocalSystem'
     Why = 'A compromised site running as LocalSystem owns the whole server (here: a domain controller).'
     Test = { param($n, $p) if ($p.Identity -eq 'LocalSystem') { New-CheckResult 'Fail' 'identityType=LocalSystem' } else { New-CheckResult 'Pass' "identityType=$($p.Identity)" } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-ItemProperty "IIS:\AppPools\$Target" -Name processModel.identityType -Value ApplicationPoolIdentity } }
  @{ Id = 'WF-SEC-04'; Cat = 'Security'; Sev = 'High'; Scope = 'Site'; Title = 'CORS does not allow every origin'
     Why = 'Access-Control-Allow-Origin: * lets any website read responses from this site in a user''s browser.'
     Test = { param($n, $s) if ($s.Settings.Headers -match '(^|; )Access-Control-Allow-Origin=\*($|;)') { New-CheckResult 'Fail' 'Access-Control-Allow-Origin=*' } else { New-CheckResult 'Pass' 'No wildcard CORS header' } }
     Value = { param($site, $golden) $g = "$($golden.Flat["Site|$site|Settings.Headers"])"; if ($g -match 'Access-Control-Allow-Origin=([^;]+)' -and $matches[1] -ne '*') { $matches[1].Trim() } else { '' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration
       Remove-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -AtElement @{ name = 'Access-Control-Allow-Origin' } -ErrorAction SilentlyContinue
       if ($Value) { Add-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -Value @{ name = 'Access-Control-Allow-Origin'; value = $Value } } } }
  @{ Id = 'WF-SEC-05'; Cat = 'Security'; Sev = 'Medium'; Scope = 'Site'; Title = 'X-Content-Type-Options: nosniff is sent'
     Why = 'Stops browsers from MIME-sniffing responses into executable content.'
     Test = { param($n, $s) if ($s.Settings.Headers -match '(^|; )X-Content-Type-Options=nosniff') { New-CheckResult 'Pass' 'Header present' } else { New-CheckResult 'Fail' 'Header missing' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration
       Remove-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -AtElement @{ name = 'X-Content-Type-Options' } -ErrorAction SilentlyContinue
       Add-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -Value @{ name = 'X-Content-Type-Options'; value = 'nosniff' } } }
  @{ Id = 'WF-SEC-06'; Cat = 'Security'; Sev = 'Medium'; Scope = 'Site'; Title = 'Request logging is enabled'
     Why = 'Without W3C logs there is no record of who requested what during an incident.'
     Test = { param($n, $s) if ($s.LogEnabled) { New-CheckResult 'Pass' "Logging to $($s.LogDir)" } else { New-CheckResult 'Fail' 'logFile enabled=false' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-ItemProperty "IIS:\Sites\$Target" -Name logFile.enabled -Value $true } }
  @{ Id = 'WF-SEC-07'; Cat = 'Security'; Sev = 'High'; Scope = 'Site'; Title = 'Basic authentication is not used without HTTPS'
     Why = 'Basic auth sends passwords in clear text over HTTP.'
     Test = { param($n, $s) $https = @($s.Bindings | Where-Object Protocol -eq 'https').Count; if ($s.Settings.BasicAuth -and -not $https) { New-CheckResult 'Fail' 'Basic auth on, no HTTPS binding' } elseif ($s.Settings.BasicAuth) { New-CheckResult 'Warn' 'Basic auth on (HTTPS present)' } else { New-CheckResult 'Pass' 'Basic auth off' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Location $Target -Filter 'system.webServer/security/authentication/basicAuthentication' -Name enabled -Value $false } }
  @{ Id = 'WF-SEC-08'; Cat = 'Security'; Sev = 'Low'; Scope = 'Site'; Title = 'Site has an HTTPS binding'
     Why = 'Traffic to internal sites can still be sniffed or tampered with on the network.'
     Test = { param($n, $s) if (@($s.Bindings | Where-Object Protocol -eq 'https').Count) { New-CheckResult 'Pass' 'HTTPS binding present' } else { New-CheckResult 'Fail' 'HTTP only' } }
     Manual = 'Request a certificate for the host names, then: New-WebBinding -Name <site> -Protocol https -Port 443 -HostHeader <host> -SslFlags 1; (Get-WebBinding -Name <site> -Protocol https).AddSslCertificate(<thumbprint>, ''My'')' }
  @{ Id = 'WF-SEC-09'; Cat = 'Security'; Sev = 'High'; Scope = 'Site'; Title = 'Bound certificates are valid and not expiring soon'
     Why = 'An expired or missing certificate takes the HTTPS site down for every user.'
     Test = { param($n, $s, $node) $hs = @($s.Bindings | Where-Object Cert | ForEach-Object Cert | Sort-Object -Unique); if (-not $hs.Count) { return (New-CheckResult 'NA' 'No HTTPS bindings') }
       $bad = foreach ($h in $hs) { $c = @($node.Certs | Where-Object Thumb -eq $h)[0]; if (-not $c -or $c.Missing) { "missing $h" } else { $d = ([datetime]$c.NotAfter - (Get-Date).ToUniversalTime()).TotalDays; if ($d -lt $Cfg.CertWarnDays) { "$($c.Subject) expires in $([int]$d) days" } } }
       $self = @($hs | Where-Object { $c = @($node.Certs | Where-Object Thumb -eq $_)[0]; $c -and $c.SelfSigned })
       if ($bad) { New-CheckResult 'Fail' ($bad -join '; ') } elseif ($self.Count) { New-CheckResult 'Warn' 'Valid, but self-signed' } else { New-CheckResult 'Pass' 'Valid' } }
     Manual = 'Renew or replace the certificate, then rebind it on every node of the farm.' }
  @{ Id = 'WF-SEC-10'; Cat = 'Security'; Sev = 'Low'; Scope = 'Site'; Title = 'HTTPS sites send Strict-Transport-Security'
     Why = 'HSTS stops browsers from being downgraded to HTTP.'
     Test = { param($n, $s) if (-not @($s.Bindings | Where-Object Protocol -eq 'https').Count) { return (New-CheckResult 'NA' 'No HTTPS binding') }; if ($s.Settings.Headers -match 'Strict-Transport-Security=') { New-CheckResult 'Pass' 'HSTS present' } else { New-CheckResult 'Fail' 'HSTS missing' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Add-WebConfigurationProperty -PSPath "IIS:\Sites\$Target" -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -Value @{ name = 'Strict-Transport-Security'; value = 'max-age=31536000' } } }
  @{ Id = 'WF-HLT-01'; Cat = 'Health'; Sev = 'High'; Scope = 'Site'; Title = 'Site is started'
     Why = 'A stopped site returns errors on this node while the others serve traffic.'
     Test = { param($n, $s) if ($s.State -eq 'Started') { New-CheckResult 'Pass' 'Started' } else { New-CheckResult 'Fail' "State=$($s.State)" } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Start-Website -Name $Target } }
  @{ Id = 'WF-HLT-02'; Cat = 'Health'; Sev = 'High'; Scope = 'AppPool'; Title = 'App pool is started'
     Why = 'A stopped pool returns 503 for every application assigned to it.'
     Test = { param($n, $p) if ($p.State -eq 'Started') { New-CheckResult 'Pass' 'Started' } else { New-CheckResult 'Fail' "State=$($p.State)" } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Start-WebAppPool -Name $Target } }
  @{ Id = 'WF-HLT-03'; Cat = 'Health'; Sev = 'High'; Scope = 'Site'; Title = 'Site responds on every binding'
     Why = 'Checks each host name on this node directly, bypassing DNS and load balancers.'
     Test = { param($n, $s, $node) $ps = @($node.Probes | Where-Object Site -eq $s.Name); if (-not $ps.Count) { return (New-CheckResult 'NA' 'No HTTP bindings') }
       $bad = @($ps | Where-Object { -not ($_.Status -ge 200 -and $_.Status -lt 400) -and $_.Status -ne 401 })
       if ($bad.Count) { New-CheckResult 'Fail' (($bad | ForEach-Object { "$($_.Url) -> $(if ($_.Status) { $_.Status } else { $_.Error })" }) -join '; ') } else { New-CheckResult 'Pass' (($ps | ForEach-Object { "$($_.Url) $($_.Status) $($_.Ms)ms" }) -join '; ') } }
     Manual = 'Check the site''s app pool, the WAS/W3SVC events in the Health tab and the HTTPERR log.' }
  @{ Id = 'WF-HLT-04'; Cat = 'Health'; Sev = 'Low'; Scope = 'AppPool'; Title = 'Rapid-fail protection is enabled'
     Why = 'Stops a crashing app from consuming the server.'
     Test = { param($n, $p) if ($p.RapidFail) { New-CheckResult 'Pass' 'Enabled' } else { New-CheckResult 'Fail' 'Disabled' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-ItemProperty "IIS:\AppPools\$Target" -Name failure.rapidFailProtection -Value $true } }
  @{ Id = 'WF-SRV-01'; Cat = 'Security'; Sev = 'Low'; Scope = 'Server'; Title = 'X-Powered-By header is removed'
     Why = 'Advertises the framework to attackers.'
     Test = { param($n, $v) if ($v.XPoweredBy) { New-CheckResult 'Fail' 'X-Powered-By present in applicationHost.config' } else { New-CheckResult 'Pass' 'Removed' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Remove-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -AtElement @{ name = 'X-Powered-By' } } }
  @{ Id = 'WF-SRV-02'; Cat = 'Security'; Sev = 'Low'; Scope = 'Server'; Title = 'Server header is suppressed'
     Why = 'Advertises the IIS version to attackers.'
     Test = { param($n, $v) if ($v.RemoveServerHeader) { New-CheckResult 'Pass' 'removeServerHeader=true' } else { New-CheckResult 'Fail' 'removeServerHeader=false' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.webServer/security/requestFiltering' -Name removeServerHeader -Value $true } }
  @{ Id = 'WF-SRV-03'; Cat = 'Security'; Sev = 'High'; Scope = 'Server'; Title = 'SSL 3.0, TLS 1.0 and TLS 1.1 are disabled'
     Why = 'Legacy protocols have known attacks; most compliance frameworks require TLS 1.2+.'
     Test = { param($n, $v) $on = @('Ssl30', 'Tls10', 'Tls11' | Where-Object { "$($v[$_])" -like 'Enabled*' }); if ($on.Count) { New-CheckResult 'Fail' "Enabled: $($on -join ', ')" } else { New-CheckResult 'Pass' "SSL3 $($v.Ssl30); TLS1.0 $($v.Tls10); TLS1.1 $($v.Tls11)" } }
     Manual = 'foreach ($p in ''TLS 1.0'',''TLS 1.1'') { New-Item "HKLM:\SYSTEM\CurrentControlSet\Control\SecurityProviders\SCHANNEL\Protocols\$p\Server" -Force | New-ItemProperty -Name Enabled -Value 0 -PropertyType DWord -Force }  # then reboot in a maintenance window' }
  @{ Id = 'WF-SRV-04'; Cat = 'Security'; Sev = 'Medium'; Scope = 'Server'; Title = 'WebDAV publishing is not installed'
     Why = 'WebDAV adds write verbs and has a long CVE history.'
     Test = { param($n, $v) if ($v.WebDAV) { New-CheckResult 'Fail' 'Web-DAV-Publishing installed' } else { New-CheckResult 'Pass' 'Not installed' } }
     Manual = 'Uninstall-WindowsFeature Web-DAV-Publishing' }
  @{ Id = 'WF-SRV-05'; Cat = 'Security'; Sev = 'Low'; Scope = 'Server'; Title = 'Default Web Site is stopped'
     Why = 'The default site answers any host name and is rarely patched or monitored.'
     Test = { param($n, $v, $node) $d = @($node.Sites | Where-Object Name -eq 'Default Web Site')[0]; if (-not $d) { New-CheckResult 'Pass' 'Removed' } elseif ($d.State -eq 'Started') { New-CheckResult 'Fail' 'Started' } else { New-CheckResult 'Pass' $d.State } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Stop-Website -Name 'Default Web Site'; Set-ItemProperty 'IIS:\Sites\Default Web Site' -Name serverAutoStart -Value $false } }
  @{ Id = 'WF-SRV-06'; Cat = 'Security'; Sev = 'Medium'; Scope = 'Server'; Title = 'IIS configuration audit log is enabled'
     Why = 'Without it this tracker cannot tell who changed IIS configuration.'
     Test = { param($n, $v) if ($v.ConfigAuditLog) { New-CheckResult 'Pass' 'Enabled' } else { New-CheckResult 'Fail' 'Microsoft-IIS-Configuration/Operational disabled' } }
     Fix = { param($Target, $Value) $l = Get-WinEvent -ListLog 'Microsoft-IIS-Configuration/Operational'; $l.IsEnabled = $true; $l.MaximumSizeInBytes = 64MB; $l.SaveChanges() } }
  @{ Id = 'WF-SRV-07'; Cat = 'Health'; Sev = 'High'; Scope = 'Server'; Title = 'WAS and W3SVC services are running'
     Why = 'Nothing is served when either service is stopped.'
     Test = { param($n, $v) if ($v.W3SVC -eq 'Running' -and $v.WAS -eq 'Running') { New-CheckResult 'Pass' 'Running' } else { New-CheckResult 'Fail' "WAS=$($v.WAS) W3SVC=$($v.W3SVC)" } }
     Fix = { param($Target, $Value) Start-Service WAS; Start-Service W3SVC } }
  @{ Id = 'WF-SRV-08'; Cat = 'Security'; Sev = 'High'; Scope = 'Server'; Title = 'Directory browsing is disabled server-wide'
     Why = 'A server-level default turns listings on for every site that does not override it.'
     Test = { param($n, $v) if ($v.DirectoryBrowse) { New-CheckResult 'Fail' 'Enabled in applicationHost.config' } else { New-CheckResult 'Pass' 'Disabled' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration; Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.webServer/directoryBrowse' -Name enabled -Value $false } }
  @{ Id = 'WF-SRV-09'; Cat = 'Security'; Sev = 'High'; Scope = 'Server'; Title = 'Backup, config and script files are not downloadable'
     Why = 'A MIME map for .bak, .config, .sql, .ps1 and similar lets anyone download leftover backups and source, often with connection strings in them.'
     Test = { param($n, $v) if ($null -eq $v.MimeMaps) { New-CheckResult 'NA' 'Not collected' } elseif ($v.MimeMaps -match 'risky: (\S.*)$') { New-CheckResult 'Fail' "Served: $($matches[1])" } else { New-CheckResult 'Pass' 'None served' } }
     Fix = { param($Target, $Value) Import-Module WebAdministration
       foreach ($e in '.bak', '.config', '.old', '.sql', '.ps1', '.log', '.mdb') { if (Get-WebConfiguration -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter "system.webServer/staticContent/mimeMap[@fileExtension='$e']") { Remove-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.webServer/staticContent' -Name '.' -AtElement @{ fileExtension = $e } } } } }
)
if ($ListRules) { $Rules | ForEach-Object { [pscustomobject]@{ Id = $_.Id; Category = $_.Cat; Severity = $_.Sev; Scope = $_.Scope; Title = $_.Title; AutoFix = [bool]$_.Fix } } | Format-Table -AutoSize; return }

function Get-PoolsForSite($node, $siteName) { @($node.Sites | Where-Object Name -eq $siteName | ForEach-Object { $_.Apps } | ForEach-Object Pool | Sort-Object -Unique) }
function Get-SiteForPool($node, $pool) { @($node.Sites | Where-Object { @($_.Apps | Where-Object Pool -eq $pool).Count } | ForEach-Object Name) }
function Invoke-Compliance($nodes, $golden) {
  $excl = @($Cfg.ComplianceExcludeSites)
  $out = [Collections.Generic.List[object]]::new()
  foreach ($n in $nodes) {
    if ($n.Status -ne 'Online') { continue }
    $sitePools = @($n.Sites | Where-Object { $excl -notcontains $_.Name } | ForEach-Object { $_.Apps } | ForEach-Object Pool | Sort-Object -Unique)
    foreach ($r in $Rules) {
      $targets = switch ($r.Scope) {
        'Server' { [pscustomobject]@{ N = '(server)'; O = $n.Server } }
        'Site' { $n.Sites | Where-Object { $excl -notcontains $_.Name } | ForEach-Object { [pscustomobject]@{ N = $_.Name; O = $_ } } }
        'AppPool' { $n.Pools | Where-Object { $sitePools -contains $_.Name } | ForEach-Object { [pscustomobject]@{ N = $_.Name; O = $_ } } }
      }
      foreach ($t in $targets) {
        $res = try { & $r.Test $t.N $t.O $n } catch { New-CheckResult 'Warn' "Check failed: $($_.Exception.Message)" }
        $site = switch ($r.Scope) { 'Site' { $t.N } 'AppPool' { (Get-SiteForPool $n $t.N) -join ', ' } default { '' } }
        $val = if ($r.Value -and $res.Status -eq 'Fail') { & $r.Value $t.N $golden } else { $null }
        $cmd = if ($r.Fix) { ".\Invoke-WebFarmTracker.ps1 -Fix -RuleId $($r.Id) -Server $($n.Name)" + $(if ($r.Scope -ne 'Server') { " -Target '$($t.N)'" } else { '' }) } else { $r.Manual }
        $out.Add([ordered]@{ Rule = $r.Id; Cat = $r.Cat; Sev = $r.Sev; Scope = $r.Scope; Title = $r.Title; Why = $r.Why; Server = $n.Name; Target = $t.N; Site = $site
            Status = $res.Status; Detail = $res.Detail; Fixable = [bool]$r.Fix; FixValue = $val; Command = $cmd })
      }
    }
  }
  , $out
}
function Get-Score($findings) {
  $f = @($findings | Where-Object { $_.Status -in 'Pass', 'Fail', 'Warn' }); if (-not $f.Count) { return 100 }
  $tot = ($f | ForEach-Object { $W[$_.Sev] } | Measure-Object -Sum).Sum
  $ok = ($f | ForEach-Object { if ($_.Status -eq 'Pass') { $W[$_.Sev] } elseif ($_.Status -eq 'Warn') { $W[$_.Sev] / 2 } else { 0 } } | Measure-Object -Sum).Sum
  [int][Math]::Round(100 * $ok / $tot)
}

# ---------------------------------------------------------------- flatten a node snapshot into comparable key/value pairs (node-independent keys)
function Get-Flat($node) {
  $f = [ordered]@{}
  foreach ($k in $node.Server.Keys) { if ($k -notin 'OS') { $f["Server|(server)|$k"] = "$($node.Server[$k])" } }
  foreach ($p in $node.Pools) { foreach ($k in $p.Keys) { if ($k -ne 'Name') { $f["AppPool|$($p.Name)|$k"] = "$($p[$k])" } } }
  foreach ($s in $node.Sites) {
    $b = "Site|$($s.Name)"
    $f["$b|State"] = "$($s.State)"; $f["$b|AutoStart"] = "$($s.AutoStart)"; $f["$b|LogEnabled"] = "$($s.LogEnabled)"; $f["$b|LogDir"] = "$($s.LogDir)"
    $f["$b|Bindings"] = (@($s.Bindings | ForEach-Object { "$($_.Protocol) $($_.Info)$(if ($_.Cert) { " cert=$($_.Cert.Substring(0,8))" })$(if ($_.Sni) { ' sni' })" } | Sort-Object) -join '; ')
    $f["$b|Applications"] = (@($s.Apps | ForEach-Object { "$($_.Path) -> $($_.Pool)" } | Sort-Object) -join '; ')
    $f["$b|VirtualDirectories"] = (@($s.Apps | ForEach-Object { $_.VDirs } | ForEach-Object { "$($_.Base)/ -> $($_.Phys)" } | Sort-Object) -join '; ')
    foreach ($k in $s.Settings.Keys) { $f["$b|Settings.$k"] = "$($s.Settings[$k])" }
  }
  foreach ($c in $node.Content) { $f["File|$($c.Site)|$($c.Key)"] = $c.Hash }
  $f
}
function Split-Key($k) { $a = $k -split '\|', 3; @{ Kind = $a[0]; Object = $a[1]; Item = $a[2] } }

# ---------------------------------------------------------------- severity
$ExecExt = @($Cfg.ExecutableExtensions)
function Get-Severity($kind, $item, $action) {
  switch ($kind) {
    'File' {
      $ext = [IO.Path]::GetExtension($item).ToLower(); $name = [IO.Path]::GetFileName($item).ToLower()
      if ($action -eq 'Added' -and $ExecExt -contains $ext) { return @('Critical', 'New executable/server-side file in a web root') }
      if ($name -eq 'web.config' -or $ext -eq '.config') { return @('High', 'Configuration file changed') }
      if ($ExecExt -contains $ext -or $ext -eq '.dll') { return @('High', 'Server-side code changed') }
      if ($action -eq 'Removed') { return @('Medium', 'Content removed') }
      if ($ext -in '.js', '.html', '.htm', '.json') { return @('Medium', 'Served content changed') }
      return @('Low', 'Content changed')
    }
    'Site' {
      if ($action -ne 'Modified') { return @('High', "Site $($action.ToLower())") }
      if ($item -match '^(Bindings|State|VirtualDirectories|Applications)$|Auth|DirectoryBrowse|ErrorMode') { return @('High', 'Security or availability setting changed') }
      if ($item -match 'Headers|LogEnabled') { return @('Medium', 'Site setting changed') }
      return @('Low', 'Site setting changed')
    }
    'AppPool' {
      if ($action -ne 'Modified') { return @('Medium', "App pool $($action.ToLower())") }
      if ($item -in 'Identity', 'User', 'State') { return @('High', 'Identity or state changed') }
      return @('Medium', 'App pool setting changed')
    }
    'Server' {
      if ($item -in 'Tls10', 'Tls11', 'Ssl30', 'WebDAV', 'DirectoryBrowse', 'ConfigAuditLog', 'W3SVC', 'WAS', 'Features') { return @('High', 'Server security or service setting changed') }
      return @('Medium', 'Server setting changed')
    }
  }
  @('Low', '')
}

# ---------------------------------------------------------------- line diff stats for text files
function Get-LineDiffStat([string]$a, [string]$b) {
  $x = @(($a -replace "`r", '') -split "`n"); $y = @(($b -replace "`r", '') -split "`n")
  $hx = @{}; foreach ($l in $x) { $hx[$l] = 1 + [int]$hx[$l] }
  $hy = @{}; foreach ($l in $y) { $hy[$l] = 1 + [int]$hy[$l] }
  $add = 0; foreach ($k in $hy.Keys) { $add += [Math]::Max(0, $hy[$k] - [int]$hx[$k]) }
  $del = 0; foreach ($k in $hx.Keys) { $del += [Math]::Max(0, $hx[$k] - [int]$hy[$k]) }
  "+$add -$del lines"
}

# fields collected for a kind of object (Site / AppPool / Server), to tell a new field in the collector from a real change
function Get-ItemSet($flat) { $h = @{}; foreach ($k in $flat.Keys) { $s = Split-Key $k; if ($s.Kind -in 'Site', 'AppPool', 'Server') { $h["$($s.Kind)|$($s.Item)"] = 1 } }; $h }

# ---------------------------------------------------------------- releases
function Get-Releases { @(Read-JsonFile $P.Releases @()) }
function Save-Releases($r) { Write-JsonFile $P.Releases @($r) }
function Find-Release([string]$tUtc, [string]$whenUtc) {
  $grace = ($IntervalMinutes + 2) * 60
  foreach ($r in (Get-Releases | Sort-Object { $_.Start } -Descending)) {
    $s = [datetime]::Parse($r.Start).ToUniversalTime(); $e = if ($r.End) { [datetime]::Parse($r.End).ToUniversalTime() } else { (Get-Date).ToUniversalTime() }
    foreach ($t in @($whenUtc, $tUtc)) { if ($t) { $d = [datetime]::Parse($t).ToUniversalTime(); if ($d -ge $s -and $d -le $e) { return $r } } }
    if ($tUtc) { $d = [datetime]::Parse($tUtc).ToUniversalTime(); if ($d -ge $s -and $d -le $e.AddSeconds($grace) -and $whenUtc -and [datetime]::Parse($whenUtc).ToUniversalTime() -le $e) { return $r } }
  }
  $null
}

if ($BeginRelease) {
  $chg = Assert-Change 'Opening a release window'
  if ($chg) { $BeginRelease = "$($chg.number) $BeginRelease" }
  $rs = @(Get-Releases | ForEach-Object { if (-not $_.End) { $_.End = NowUtc }; $_ })
  $rel = [ordered]@{ Name = $BeginRelease; Kind = 'Release'; Start = (NowUtc); End = (Get-Date).ToUniversalTime().AddMinutes($ReleaseMinutes).ToString('yyyy-MM-ddTHH:mm:ssZ'); By = $Me; ChangeId = $(if ($chg) { $chg.number }) }
  if ($chg) { $null = Set-CcState -Number $chg.number -State Implement -By $Me -Note "Release window '$BeginRelease' opened" -Release $BeginRelease }
  Save-Releases ($rs + $rel); Write-Log "Release window '$BeginRelease' opened by $Me until $($rel.End)"
  "Release window '$BeginRelease' is open until $($rel.End) UTC. Changes detected in it are tagged as planned."
  return
}
if ($EndRelease) {
  $rs = @(Get-Releases); $open = @($rs | Where-Object { -not $_.End -or [datetime]::Parse($_.End).ToUniversalTime() -gt (Get-Date).ToUniversalTime() })
  foreach ($r in $open) { $r.End = NowUtc; if ($r.ChangeId) { try { $null = Set-CcState -Number $r.ChangeId -State Review -By $Me -Note "Release window '$($r.Name)' closed. Review the detected changes and close the change." } catch { Write-Warning $_ } } }
  Save-Releases $rs; Write-Log "Release window(s) closed by $Me : $(($open | ForEach-Object Name) -join ', ')"
  if ($open.Count) { "Closed: $(($open | ForEach-Object Name) -join ', ')" } else { 'No open release window.' }
  return
}

# ---------------------------------------------------------------- traffic: GeoIP enrichment and suspicious-request flags
$TrafficDir = Join-Path $Dirs.Data 'traffic'; if (-not (Test-Path $TrafficDir)) { New-Item -ItemType Directory $TrafficDir | Out-Null }
$GeoPath = Join-Path $Dirs.Cfg 'geoip.csv'
$Geo = @(); if (Test-Path $GeoPath) {
  $Geo = @(Import-Csv $GeoPath | ForEach-Object { $n, $bits = $_.Cidr -split '/'; $b = [Net.IPAddress]::Parse($n).GetAddressBytes(); [Array]::Reverse($b); $ip = [BitConverter]::ToUInt32($b, 0); $mask = if ([int]$bits -eq 0) { [uint32]0 } else { [uint32](([uint64]4294967295 -shl (32 - [int]$bits)) -band [uint64]4294967295) }
      [pscustomobject]@{ Net = $ip -band $mask; Mask = $mask; Bits = [int]$bits; City = $_.City; Country = $_.Country; Lat = [double]$_.Lat; Lon = [double]$_.Lon } } | Sort-Object Bits -Descending) }
$GeoCache = @{}
function Get-Geo([string]$ip) {
  if ($GeoCache.ContainsKey($ip)) { return $GeoCache[$ip] }
  $r = $null; $a = $null
  if ([Net.IPAddress]::TryParse($ip, [ref]$a) -and $a.AddressFamily -eq 'InterNetwork') {
    $b = $a.GetAddressBytes(); [Array]::Reverse($b); $v = [BitConverter]::ToUInt32($b, 0)
    foreach ($g in $Geo) { if (($v -band $g.Mask) -eq $g.Net) { $r = $g; break } }
  }
  $GeoCache[$ip] = $r; $r
}
function Save-Traffic($srv, $reqs, $live) {
  $sb = @{}
  foreach ($q in $reqs) {
    if (-not $q.T) { continue }
    $g = Get-Geo $q.Ip
    $why = $null
    if ($q.UA -match $Cfg.ScannerUserAgentPattern) { $why = "Scanner user agent ($($matches[1]))" }
    elseif ($q.Path -match $Cfg.SuspiciousPathPattern) { $why = "Probe for $($matches[1])" }
    elseif ($q.Status -eq 401 -and $g -and $g.Country -ne 'Internal') { $why = 'Auth failure from the internet' }
    elseif ($q.Method -notin 'GET', 'HEAD', 'POST', 'OPTIONS') { $why = "Unusual method $($q.Method)" }
    $o = [ordered]@{ T = $q.T; Server = $srv; Site = $q.Site; Ip = $q.Ip; Method = $q.Method; Path = $q.Path; Status = $q.Status; Ms = $q.Ms; UA = $q.UA
      City = $(if ($g -and $g.Country -ne 'Internal') { $g.City }); Country = $(if ($g) { $g.Country } else { 'Internal' }); Lat = $(if ($g -and $g.Country -ne 'Internal') { $g.Lat }); Lon = $(if ($g -and $g.Country -ne 'Internal') { $g.Lon }); Susp = [bool]$why; Why = $why }
    $d = $q.T.Substring(0, 10); if (-not $sb[$d]) { $sb[$d] = [Text.StringBuilder]::new() }
    [void]$sb[$d].Append((ConvertTo-Json -InputObject $o -Compress)).Append("`n")
  }
  foreach ($d in $sb.Keys) { [IO.File]::AppendAllText((Join-Path $TrafficDir "$d.jsonl"), $sb[$d].ToString(), [Text.UTF8Encoding]::new($false)) }
  $livePath = Join-Path $TrafficDir 'live.json'; $all = @{}; if (Test-Path $livePath) { $all = Read-JsonFile $livePath @{} }
  $all[$srv] = @($live | ForEach-Object { $g = Get-Geo $_.Remote; [ordered]@{ Server = $srv; Remote = $_.Remote; Port = $_.Port; State = $_.State; Country = $(if ($g) { $g.Country } else { 'Internal' }) } })
  Write-JsonFile $livePath $all
  if ($reqs.Count) { Write-Log "$srv : $($reqs.Count) new request(s) from the IIS logs" }
}

# ---------------------------------------------------------------- one collection cycle
function Invoke-Collection {
  $t0 = Get-Date
  Write-Log "=== Web farm collection start ($($Servers -join ', ')) ==="
  $state = Read-JsonFile $P.State @{}
  $golden = Read-JsonFile $P.Golden $null
  $remed = @(Read-Jsonl (Split-Path $P.Remediation) (Get-Date).ToUniversalTime().AddDays(-2) | Where-Object { $_.Kind -eq 'Remediation' })
  if (Test-Path $P.Remediation) { $remed = @(Get-Content $P.Remediation | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json -AsHashtable -DateKind String } | Where-Object { [datetime]::Parse($_.T).ToUniversalTime() -gt (Get-Date).ToUniversalTime().AddDays(-2) }) }
  $nodes = [Collections.Generic.List[object]]::new()
  $allChanges = [Collections.Generic.List[object]]::new()
  $whoEvents = [Collections.Generic.List[object]]::new()
  $warnings = [Collections.Generic.List[string]]::new()
  foreach ($srv in $Servers) {
    $snapPath = Join-Path $P.Snapshots "$($srv.ToLower()).json"
    $prev = Read-JsonFile $snapPath $null
    $prevHashes = @{}; if ($prev) { foreach ($c in $prev.Content) { $prevHashes["$($c.Site)|$($c.Key)"] = $c.Hash } }
    $ev = @{}; if ($state[$srv]) { foreach ($k in $state[$srv].Keys) { $ev[$k] = $state[$srv][$k] } }
    $args_ = @($prevHashes, $ev, [int]$Cfg.MaxFilesPerPath, [int]$Cfg.MaxTextKB, [string[]]@($Cfg.TextExtensions), [string[]]@($Cfg.ExcludePatterns), [int]$Cfg.LookbackHours)
    try {
      $raw = if ($srv -eq $env:COMPUTERNAME) { & $Collector @args_ } else { Invoke-Command -ComputerName $srv -ScriptBlock $Collector -ArgumentList $args_ -ErrorAction Stop }
      $node = ($raw | Select-Object * -ExcludeProperty PSComputerName, RunspaceId, PSShowComputerName | ConvertTo-Json -Depth 12 -Compress) | ConvertFrom-Json -AsHashtable -DateKind String
    } catch {
      $msg = ($_.Exception.Message -split "`n")[0]; Write-Log "$srv : $msg" 'WARN'; $warnings.Add("$srv : $msg")
      $nodes.Add([ordered]@{ Name = $srv; Status = 'Offline'; Detail = $msg; Sites = @(); Pools = @(); Server = @{}; Probes = @(); Certs = @(); Content = @() }); continue
    }
    $node.Name = $srv; $node.Status = 'Online'; $node.Detail = (@($node.Warnings) -join '; ')
    foreach ($w in $node.Warnings) { $warnings.Add("$srv : $w"); Write-Log "$srv : $w" 'WARN' }
    # carry over text for unchanged files
    if ($prev) { $pt = @{}; foreach ($c in $prev.Content) { if ($c.Text) { $pt["$($c.Site)|$($c.Key)|$($c.Hash)"] = $c.Text } }; foreach ($c in $node.Content) { if (-not $c.Text) { $c.Text = $pt["$($c.Site)|$($c.Key)|$($c.Hash)"] } } }
    $state[$srv] = $node.EvState
    Save-Traffic $srv @($node.Requests) @($node.Live)
    $node.Remove('Requests')
    $nowT = NowUtc
    foreach ($e in @($node.ConfigEvents) + @($node.FileEvents)) { if ($e) { $e.Server = $srv; $whoEvents.Add($e) } }

    # ---- diff against previous snapshot
    if ($prev) {
      $fa = Get-Flat $prev; $fb = Get-Flat $node
      $prevContent = @{}; foreach ($c in $prev.Content) { $prevContent["$($c.Site)|$($c.Key)"] = $c }
      $curContent = @{}; foreach ($c in $node.Content) { $curContent["$($c.Site)|$($c.Key)"] = $c }
      $objA = @{}; foreach ($k in $fa.Keys) { $s = Split-Key $k; if ($s.Kind -in 'Site', 'AppPool') { $objA["$($s.Kind)|$($s.Object)"] = 1 } }
      $objB = @{}; foreach ($k in $fb.Keys) { $s = Split-Key $k; if ($s.Kind -in 'Site', 'AppPool') { $objB["$($s.Kind)|$($s.Object)"] = 1 } }
      $itemsA = Get-ItemSet $fa
      $raw = [Collections.Generic.List[object]]::new()
      foreach ($o in $objB.Keys) { if (-not $objA[$o]) { $s = $o -split '\|'; $raw.Add(@{ Kind = $s[0]; Object = $s[1]; Item = '(object)'; Action = 'Added'; Before = $null; After = (($fb.Keys | Where-Object { $_.StartsWith("$o|") } | ForEach-Object { "$((Split-Key $_).Item)=$($fb[$_])" }) -join "`n") }) } }
      foreach ($o in $objA.Keys) { if (-not $objB[$o]) { $s = $o -split '\|'; $raw.Add(@{ Kind = $s[0]; Object = $s[1]; Item = '(object)'; Action = 'Removed'; Before = (($fa.Keys | Where-Object { $_.StartsWith("$o|") } | ForEach-Object { "$((Split-Key $_).Item)=$($fa[$_])" }) -join "`n"); After = $null }) } }
      foreach ($k in @($fa.Keys) + @($fb.Keys) | Sort-Object -Unique) {
        $s = Split-Key $k; $o = "$($s.Kind)|$($s.Object)"
        if ($s.Kind -in 'Site', 'AppPool' -and (-not $objA[$o] -or -not $objB[$o])) { continue }
        if (-not $fa.Contains($k) -and $s.Kind -in 'Site', 'AppPool', 'Server' -and -not $itemsA["$($s.Kind)|$($s.Item)"]) { continue }   # field newly collected by this version, not a change
        $a = $fa[$k]; $b = $fb[$k]
        if ($fa.Contains($k) -and $fb.Contains($k) -and $a -ceq $b) { continue }
        $act = if (-not $fa.Contains($k)) { 'Added' } elseif (-not $fb.Contains($k)) { 'Removed' } else { 'Modified' }
        $raw.Add(@{ Kind = $s.Kind; Object = $s.Object; Item = $s.Item; Action = $act; Before = $a; After = $b })
      }
      foreach ($r in $raw) {
        $sev = Get-Severity $r.Kind $r.Item $r.Action
        $c = [ordered]@{ Id = ([guid]::NewGuid().ToString('N').Substring(0, 10)); T = $nowT; Server = $srv; Kind = $r.Kind; Object = $r.Object; Item = $r.Item; Action = $r.Action
          Before = $r.Before; After = $r.After; Sev = $sev[0]; Why = $sev[1]; When = $null; Who = $null; WhoSrc = $null; Release = $null; Planned = $false; Remediation = $null; PrevT = $prev.Collected }
        if ($r.Kind -eq 'File') {
          $pc = $prevContent["$($r.Object)|$($r.Item)"]; $cc = $curContent["$($r.Object)|$($r.Item)"]
          $c.Phys = if ($cc) { $cc.Phys } else { $pc.Phys }
          $c.When = if ($cc) { $cc.MTime } else { $null }
          $c.SizeBefore = if ($pc) { $pc.Size }; $c.SizeAfter = if ($cc) { $cc.Size }
          $tb = if ($pc) { $pc.Text }; $ta = if ($cc) { $cc.Text }
          if ($tb -or $ta) { $c.TextBefore = $tb; $c.TextAfter = $ta; $c.DiffStat = Get-LineDiffStat "$tb" "$ta" }
          $c.Before = if ($pc) { "$($pc.Hash.Substring(0,12))… ($($pc.Size) bytes)" }; $c.After = if ($cc) { "$($cc.Hash.Substring(0,12))… ($($cc.Size) bytes)" }
        }
        $allChanges.Add($c)
      }
    }
    Write-JsonFile $snapPath $node
    $nodes.Add($node)
    Write-Log "$srv : online, $(@($node.Sites).Count) sites, $(@($node.Content).Count) files, $(@($allChanges | Where-Object Server -eq $srv).Count) change(s)"
  }

  # ---- who / when / release attribution
  $win = [int]$Cfg.WhoWindowMinutes
  foreach ($c in $allChanges) {
    $t = [datetime]::Parse($c.T).ToUniversalTime(); $lo = $t.AddMinutes(-($IntervalMinutes + $win));
    # 1. this tool's own remediation
    # a fix re-collects straight away, so it can only explain changes in the first collection after it (T > previous
    # collection), and it only touches configuration: IIS settings or a web.config, never other content files
    $rlo = if ($c.PrevT) { [datetime]::Parse($c.PrevT).ToUniversalTime() } else { $lo }
    $isCfg = $c.Kind -ne 'File' -or $c.Item -like '*/web.config'
    $rm = @($remed | Where-Object { $isCfg -and $_.Server -eq $c.Server -and $_.Result -eq 'OK' -and [datetime]::Parse($_.T).ToUniversalTime() -ge $rlo -and [datetime]::Parse($_.T).ToUniversalTime() -le $t -and (
          $_.Target -eq $c.Object -or $_.Site -eq $c.Object -or ($c.Kind -eq 'Server' -and $_.Scope -eq 'Server') -or ($c.Kind -eq 'File' -and $_.Site -eq $c.Object) -or ($c.Kind -eq 'AppPool' -and $_.Target -eq $c.Object)) } | Sort-Object { $_.T } -Descending)
    if ($rm.Count) { $c.Who = $rm[0].By; $c.WhoSrc = "Remediation $($rm[0].Rule)"; $c.Remediation = $rm[0].Rule; $c.When = if ($c.When) { $c.When } else { $rm[0].T } }
    else {
      $cand = @($whoEvents | Where-Object { $_.Server -eq $c.Server -and [datetime]::Parse($_.T).ToUniversalTime() -ge $lo -and [datetime]::Parse($_.T).ToUniversalTime() -le $t.AddMinutes(1) })
      $m = $null
      if ($c.Kind -eq 'File' -and $c.Phys) { $m = @($cand | Where-Object { $_.Src -eq 'Security-4663' -and $_.Path -eq $c.Phys } | Sort-Object { $_.T } -Descending)[0] }
      if (-not $m -and $c.Kind -eq 'File' -and $c.Phys) { $dir = Split-Path $c.Phys; $m = @($cand | Where-Object { $_.Src -eq 'Security-4663' -and $_.Path -like "$dir*" } | Sort-Object { $_.T } -Descending)[0] }
      if (-not $m -and $c.Kind -ne 'File') {
        $m = @($cand | Where-Object { $_.Src -eq 'IIS-Config' -and ("$($_.Object) $($_.Path) $($_.Text)" -match [regex]::Escape($c.Object)) } | Sort-Object { $_.T } -Descending)[0]
        if (-not $m) { $m = @($cand | Where-Object { $_.Src -eq 'IIS-Config' } | Sort-Object { $_.T } -Descending)[0] }
        if (-not $m -and $c.Item -like 'Settings.*') { $m = @($cand | Where-Object { $_.Src -eq 'Security-4663' -and $_.Path -like '*\web.config' } | Sort-Object { $_.T } -Descending)[0] }
      }
      if ($m) { $c.Who = $m.Who; $c.WhoSrc = $m.Src; if ($c.When) { $c.FileTime = $c.When }; $c.When = $m.T }   # the audit event time wins: file times can be copied or forged
    }
    $rel = if ($c.Remediation) { $null } else { Find-Release $c.T $c.When }
    if ($c.Remediation) { $c.Release = if ($rm[0].Release) { $rm[0].Release } else { "Remediation ($($c.Remediation))" }; $c.Planned = $true }
    elseif ($rel) { $c.Release = $rel.Name; $c.Planned = $true }
  }
  foreach ($c in $allChanges) { Add-Jsonl (Join-Path $P.Changes ("{0}.jsonl" -f $c.T.Substring(0, 10))) $c }
  foreach ($e in $whoEvents) { Add-Jsonl (Join-Path $P.Events ("{0}.jsonl" -f $e.T.Substring(0, 10))) $e }
  foreach ($n in $nodes) { foreach ($e in @($n.WasEvents)) { if ($e) { $e.Server = $n.Name; Add-Jsonl (Join-Path $P.Events ("{0}.jsonl" -f $e.T.Substring(0, 10))) $e } } }
  Write-JsonFile $P.State $state

  # ---- golden baseline (first run: approve automatically)
  $online = @($nodes | Where-Object Status -eq 'Online')
  if (-not $golden -and $online.Count) {
    $golden = [ordered]@{ Approved = (NowUtc); By = $Me; From = $online[0].Name; Note = 'Automatic: first collection'; Flat = (Get-Flat $online[0]) }
    Write-JsonFile $P.Golden $golden; Write-Log "Golden baseline created automatically from $($online[0].Name)"
  }

  # ---- drift
  $volatile = 'State$|^Server\|\(server\)\|(W3SVC|WAS)$'
  $drift = [Collections.Generic.List[object]]::new()
  if ($golden) {
    foreach ($n in $online) {
      $f = Get-Flat $n; $itemsG = Get-ItemSet $golden.Flat
      foreach ($k in @($golden.Flat.Keys) + @($f.Keys) | Sort-Object -Unique) {
        if ($golden.Flat[$k] -ceq $f[$k] -and $golden.Flat.Contains($k) -eq $f.Contains($k)) { continue }
        $sk = Split-Key $k; if (-not $golden.Flat.Contains($k) -and $sk.Kind -in 'Site', 'AppPool', 'Server' -and -not $itemsG["$($sk.Kind)|$($sk.Item)"]) { continue }
        $s = Split-Key $k
        $drift.Add([ordered]@{ Type = 'Golden'; Server = $n.Name; Kind = $s.Kind; Object = $s.Object; Item = $s.Item
            Golden = $(if ($golden.Flat.Contains($k)) { $golden.Flat[$k] } else { '(absent)' }); Current = $(if ($f.Contains($k)) { $f[$k] } else { '(absent)' })
            Volatile = [bool]("$($s.Kind)|$($s.Object)|$($s.Item)" -match $volatile) })
      }
    }
  }
  $nodeDrift = [Collections.Generic.List[object]]::new()
  if ($online.Count -gt 1) {
    $flats = @{}; foreach ($n in $online) { $flats[$n.Name] = Get-Flat $n }
    $keys = $flats.Values | ForEach-Object { $_.Keys } | Sort-Object -Unique
    foreach ($k in $keys) {
      $vals = [ordered]@{}; foreach ($n in $online) { $vals[$n.Name] = if ($flats[$n.Name].Contains($k)) { $flats[$n.Name][$k] } else { '(absent)' } }
      if (@($vals.Values | Sort-Object -Unique).Count -gt 1) { $s = Split-Key $k; $nodeDrift.Add([ordered]@{ Type = 'Node'; Kind = $s.Kind; Object = $s.Object; Item = $s.Item; Values = $vals }) }
    }
  }

  # ---- compliance
  $findings = Invoke-Compliance $online $golden
  $siteScores = [ordered]@{}
  foreach ($n in $online) { foreach ($s in $n.Sites) { $siteScores["$($n.Name)|$($s.Name)"] = Get-Score @($findings | Where-Object { $_.Server -eq $n.Name -and ($_.Target -eq $s.Name -or ($_.Site -split ', ') -contains $s.Name) }) } }

  # ---- latest (what the report and the desktop app read)
  $latest = [ordered]@{
    Generated = (NowUtc); Interval = $IntervalMinutes; Servers = @($Servers)
    Nodes = @($nodes | ForEach-Object { $n = $_; [ordered]@{ Name = $n.Name; Status = $n.Status; Detail = $n.Detail; Collected = $n.Collected; Server = $n.Server; Pools = $n.Pools; Certs = $n.Certs; Probes = $n.Probes; FileCount = @($n.Content).Count
          Sites = @($n.Sites | ForEach-Object { $s = $_; $o = [ordered]@{}; foreach ($k in $s.Keys) { $o[$k] = $s[$k] }; $o.Files = @($n.Content | Where-Object Site -eq $s.Name).Count; $o.Score = $siteScores["$($n.Name)|$($s.Name)"]; $o }) } })
    Golden = $(if ($golden) { [ordered]@{ Approved = $golden.Approved; By = $golden.By; From = $golden.From; Note = $golden.Note } })
    Drift = $drift.ToArray(); NodeDrift = $nodeDrift.ToArray(); Findings = $findings.ToArray(); Score = (Get-Score $findings)
    OpenRelease = @(Get-Releases | Where-Object { $_.Kind -eq 'Release' -and (-not $_.End -or [datetime]::Parse($_.End).ToUniversalTime() -gt (Get-Date).ToUniversalTime()) })[0]
    Warnings = $warnings.ToArray()
  }
  Write-JsonFile $P.Latest $latest 14
  $status = [ordered]@{ Generated = $latest.Generated; DurationSec = [int]((Get-Date) - $t0).TotalSeconds; Servers = @($nodes | ForEach-Object { [ordered]@{ Name = $_.Name; Status = $_.Status; Detail = $_.Detail } })
    Changes = $allChanges.Count; Unplanned = @($allChanges | Where-Object { -not $_.Planned }).Count; Score = $latest.Score; Failing = @($findings | Where-Object Status -eq 'Fail').Count; Drift = @($drift | Where-Object { -not $_.Volatile }).Count; Warnings = $warnings.ToArray() }
  Write-JsonFile $P.Status $status
  # retention
  $cut = 'yyyy-MM-dd'; $old = (Get-Date).ToUniversalTime().AddDays(-[int]$Cfg.RetentionDays).ToString($cut)
  Get-ChildItem $P.Changes, $P.Events, $TrafficDir -Filter '*.jsonl' | Where-Object { $_.BaseName -lt $old } | Remove-Item -Force
  Write-Log "=== Web farm collection end: $($allChanges.Count) change(s), score $($latest.Score)%, $($status.Failing) failing check(s), $($status.Drift) drift item(s) ==="
  $latest
}

# ---------------------------------------------------------------- report
function Write-Report($latest) {
  $days = [int]$Cfg.ReportDays
  $since = (Get-Date).ToUniversalTime().AddDays(-$days)
  $changes = @(Read-Jsonl $P.Changes $since | Sort-Object { $_.T } -Descending | Select-Object -First 5000)
  $events = @(Read-Jsonl $P.Events $since | Sort-Object { $_.T } -Descending | Select-Object -First 3000)
  $remed = @(); if (Test-Path $P.Remediation) { $remed = @(Get-Content $P.Remediation | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json -AsHashtable -DateKind String } | Sort-Object { $_.T } -Descending | Select-Object -First 500) }
  $meta = [ordered]@{ Generated = $latest.Generated; Days = $days; Interval = $IntervalMinutes; Host = $env:COMPUTERNAME; Script = $PSCommandPath }
  $j = { param($o) ([string](ConvertTo-Json -InputObject $o -Depth 14 -Compress)) -replace '</', '<\/' -replace '<!--', '<\!--' }
  $tpl = [IO.File]::ReadAllText((Join-Path $Root 'Templates\webfarm.html'))
  $treq = @(Read-Jsonl $TrafficDir (Get-Date).ToUniversalTime().AddDays(-[int]$Cfg.TrafficDays) | Sort-Object { $_.T } -Descending | Select-Object -First ([int]$Cfg.MaxReportRequests))
  $live = Read-JsonFile (Join-Path $TrafficDir 'live.json') @{}
  $traffic = [ordered]@{ Requests = $treq; Live = @($live.Values | ForEach-Object { $_ }); Farm = $Cfg.FarmLocation }
  $world = [IO.File]::ReadAllText((Join-Path $Root 'Templates\world-110m.json'))
  $html = $tpl.Replace('__TRAFFIC__', (& $j $traffic)).Replace('__WORLD__', $world).Replace('__META__', (& $j $meta)).Replace('__LATEST__', (& $j $latest)).Replace('__CHANGES__', (& $j $changes)).Replace('__EVENTS__', (& $j $events)).Replace('__REMED__', (& $j $remed)).Replace('__RELEASES__', (& $j @(Get-Releases)))
  [IO.File]::WriteAllText($P.Report, $html, [Text.UTF8Encoding]::new($false))
}

# ---------------------------------------------------------------- run (one at a time across task / app / console)
$mutex = [Threading.Mutex]::new($false, 'Global\WebFarmTracker')
try { if (-not $mutex.WaitOne([TimeSpan]::FromMinutes(5))) { throw 'Another Web Farm Tracker run is still in progress.' } } catch [Threading.AbandonedMutexException] {}
try {
  if ($ApproveBaseline) {
    $latest = Invoke-Collection
    $src = if ($From) { $From } else { @($Servers)[0] }
    $snap = Read-JsonFile (Join-Path $P.Snapshots "$($src.ToLower()).json") $null
    if (-not $snap) { throw "No snapshot for $src." }
    if ($PSCmdlet.ShouldProcess("golden baseline", "Approve the current state of $src")) {
      Write-JsonFile $P.Golden ([ordered]@{ Approved = (NowUtc); By = $Me; From = $src; Note = 'Approved manually'; Flat = (Get-Flat $snap) })
      Write-Log "Golden baseline approved from $src by $Me"
      $latest = Invoke-Collection
      "Golden baseline approved from $src. Drift items now: $(@($latest.Drift | Where-Object { -not $_.Volatile }).Count)"
    }
  }
  elseif ($Fix) {
    $chg = if ($WhatIfPreference) { $null } else { Assert-Change '-Fix' }
    if ($chg) {
      if (-not @($chg.u_items).Count) { throw "Change control: $($chg.number) lists no fixes. Use -BeginRelease for release changes." }
      $RuleId = @($chg.u_items | ForEach-Object rule | Select-Object -Unique)
    }
    $latest = Invoke-Collection
    $golden = Read-JsonFile $P.Golden $null
    $todo = @($latest.Findings | Where-Object { $_.Status -eq 'Fail' -and $_.Fixable -and (-not $RuleId -or $RuleId -contains $_.Rule) -and (-not $Target -or $Target -contains $_.Target -or $Target -contains $_.Site) -and (-not $Server -or $_.Server -eq $Server) })
    if ($chg) {   # only exactly what was approved: rule + server + target (blank target = server-level)
      $todo = @($todo | Where-Object { $f = $_; @($chg.u_items | Where-Object { $_.rule -eq $f.Rule -and $_.server -eq $f.Server -and ((-not $_.target -and $f.Scope -eq 'Server') -or $_.target -eq $f.Target) }).Count })
      $null = Set-CcState -Number $chg.number -State Implement -By $Me -Note "Applying $($todo.Count) approved fix(es)"
    }
    if (-not $todo.Count) { 'Nothing to fix: no failing, auto-fixable checks match.'; if ($chg) { $null = Set-CcState -Number $chg.number -State Review -By $Me -Note 'Nothing to fix: the approved items were already compliant when the change ran.' } }
    else {
      $relName = if ($chg) { "$($chg.number) remediation" } else { 'Remediation {0:yyyy-MM-dd HH:mm}' -f (Get-Date) }
      $applied = [Collections.Generic.List[object]]::new()
      $opened = $false
      foreach ($f in $todo) {
        $rule = $Rules | Where-Object Id -eq $f.Rule
        $desc = "$($f.Rule) $($f.Title)$(if ($f.FixValue) { " (restore golden value '$($f.FixValue)')" })"
        if (-not $PSCmdlet.ShouldProcess("$($f.Server) / $($f.Target)", "Fix $desc")) { continue }
        if (-not $opened) { Save-Releases (@(Get-Releases) + [ordered]@{ Name = $relName; Kind = 'Remediation'; Start = (NowUtc); End = $null; By = $Me; ChangeId = $(if ($chg) { $chg.number }) }); $opened = $true }
        $rec = [ordered]@{ T = (NowUtc); Kind = 'Remediation'; ChangeId = $(if ($chg) { $chg.number }); By = $Me; Server = $f.Server; Rule = $f.Rule; Title = $f.Title; Scope = $f.Scope; Target = $f.Target; Site = $f.Site; Sev = $f.Sev; Before = $f.Detail; Value = $f.FixValue; Release = $relName; Result = $null; Error = $null; After = $null; Verified = $null }
        try {
          if ($f.Server -eq $env:COMPUTERNAME) { & $rule.Fix $f.Target $f.FixValue } else { Invoke-Command -ComputerName $f.Server -ScriptBlock $rule.Fix -ArgumentList $f.Target, $f.FixValue -ErrorAction Stop | Out-Null }
          $rec.Result = 'OK'
        } catch { $rec.Result = 'Error'; $rec.Error = ($_.Exception.Message -split "`n")[0] }
        Write-Log "FIX $($f.Rule) on $($f.Server)/$($f.Target) by $Me : $($rec.Result) $($rec.Error)"
        $applied.Add($rec)
      }
      if ($applied.Count) {
        Add-Content -Path $P.Remediation -Value '' -NoNewline
        foreach ($a in $applied) { Add-Jsonl $P.Remediation $a }   # written first so the next collection attributes the changes
        Start-Sleep -Seconds 2
        $latest = Invoke-Collection
        # verify and rewrite the records with the outcome
        $lines = @(Get-Content $P.Remediation | Where-Object { $_ })
        $keep = @($lines | Select-Object -First ([Math]::Max(0, $lines.Count - $applied.Count)))   # drop the provisional records (a 0..-1 range would count backwards)
        foreach ($a in $applied) {
          $now = @($latest.Findings | Where-Object { $_.Rule -eq $a.Rule -and $_.Server -eq $a.Server -and $_.Target -eq $a.Target })[0]
          $a.After = if ($now) { $now.Detail } else { '(check no longer applies)' }; $a.Verified = [bool](-not $now -or $now.Status -eq 'Pass')
        }
        [IO.File]::WriteAllText($P.Remediation, ((@($keep | Where-Object { $_ }) + @($applied | ForEach-Object { ConvertTo-Json -InputObject $_ -Depth 8 -Compress })) -join "`n") + "`n", [Text.UTF8Encoding]::new($false))
        $rs = @(Get-Releases); foreach ($r in $rs) { if ($r.Name -eq $relName -and -not $r.End) { $r.End = NowUtc } }; Save-Releases $rs
        if ($chg) {
          $bad = @($applied | Where-Object { -not $_.Verified }).Count
          $null = Set-CcState -Number $chg.number -State Review -By $Me -Release $relName -Results @($applied | ForEach-Object { [ordered]@{ rule = $_.Rule; server = $_.Server; target = $_.Target; result = $_.Result; verified = $_.Verified; before = $_.Before; after = $_.After; error = $_.Error; t = $_.T } }) -Note $(if ($bad) { "$($applied.Count - $bad) of $($applied.Count) fix(es) verified; $bad need attention." } else { "All $($applied.Count) fix(es) applied and verified." })
        }
        $applied | ForEach-Object { [pscustomobject]@{ Rule = $_.Rule; Server = $_.Server; Target = $_.Target; Result = $_.Result; Verified = $_.Verified; Before = $_.Before; After = $_.After; Error = $_.Error } } | Format-Table -AutoSize -Wrap | Out-String -Width 220
      }
    }
  }
  else { $latest = Invoke-Collection }
  if (-not $NoReport) { Write-Report $latest }
  if ($Json) { Get-Content $P.Status -Raw }
  elseif (-not $Fix -and -not $ApproveBaseline) {
    $s = Read-JsonFile $P.Status @{}
    "Report: $($P.Report) | nodes: $(@($s.Servers | Where-Object Status -eq 'Online').Count)/$(@($s.Servers).Count) online | changes this run: $($s.Changes) ($($s.Unplanned) unplanned) | compliance $($s.Score)% ($($s.Failing) failing) | drift: $($s.Drift)"
  }
} finally { $mutex.ReleaseMutex(); $mutex.Dispose() }

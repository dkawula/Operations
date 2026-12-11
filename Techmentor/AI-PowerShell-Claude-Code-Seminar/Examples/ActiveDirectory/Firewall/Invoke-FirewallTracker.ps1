<#
  Invoke-FirewallTracker.ps1 - Windows Firewall block tracker for claude.lab.
  Each run: finds enabled computers in AD, reads each reachable device's firewall profile state and the
  DROP lines added to pfirewall.log since the last run, stores them under Data\, and writes Reports\firewall.html.
  Read-only on devices (it never changes firewall settings). Logging must be on: Set-NetFirewallProfile -All -LogBlocked True
  Usage:  .\Invoke-FirewallTracker.ps1 [-Hours 24] [-RetentionDays 30]
          .\Invoke-FirewallTracker.ps1 -InstallTask [-IntervalMinutes 5]
#>
[CmdletBinding()]
param([int]$Hours = 24, [int]$RetentionDays = 30, [switch]$InstallTask, [int]$IntervalMinutes = 5)
$ErrorActionPreference = 'Stop'
$Root = $PSScriptRoot
$DataDir = Join-Path $Root 'Data'; $RepDir = Join-Path $Root 'Reports'; $LogDir = Join-Path $Root 'Logs'
foreach ($d in $DataDir, $RepDir, $LogDir) { if (-not (Test-Path $d)) { New-Item -ItemType Directory -Path $d | Out-Null } }
$LogFile = Join-Path $LogDir ('firewall-{0:yyyy-MM}.log' -f (Get-Date))
function Write-Log($m, $lvl = 'INFO') { "{0:yyyy-MM-dd HH:mm:ss} [{1}] {2}" -f (Get-Date), $lvl, $m | Add-Content $LogFile }

if ($InstallTask) {
  $exe = (Get-Command pwsh.exe -ErrorAction SilentlyContinue).Source; if (-not $exe) { $exe = 'powershell.exe' }
  $act = New-ScheduledTaskAction -Execute $exe -WorkingDirectory $Root -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`""
  $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes $IntervalMinutes)
  $set = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 30) -StartWhenAvailable
  $pr  = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive -RunLevel Highest
  Register-ScheduledTask -TaskName 'Firewall Tracker' -Action $act -Trigger $trg -Settings $set -Principal $pr -Force | Out-Null
  "Scheduled task 'Firewall Tracker' registered: every $IntervalMinutes min (runs while you are logged on)."
}

# ---------------------------------------------------------------- collection (runs ON each device)
$Collector = {
  param([string]$Since, [int64]$EvSince = 0, [int]$LookbackHours = 24)   # $Since: newest pfirewall.log line already read; $EvSince: last Security record id read
  $prof = @(Get-NetFirewallProfile | ForEach-Object { [pscustomobject]@{ Name = "$($_.Name)"; Enabled = [bool]($_.Enabled -eq 'True' -or $_.Enabled -eq $true); In = "$($_.DefaultInboundAction)"; Out = "$($_.DefaultOutboundAction)"; LogBlocked = "$($_.LogBlocked)"; Path = [Environment]::ExpandEnvironmentVariables($_.LogFileName); SizeKB = $_.LogMaxSizeKilobytes } })
  $active = @(Get-NetConnectionProfile -ErrorAction SilentlyContinue | ForEach-Object { "$($_.NetworkCategory)" } | Sort-Object -Unique)
  $rules = Get-NetFirewallRule -Enabled True -ErrorAction SilentlyContinue
  $ruleStats = [pscustomobject]@{ InAllow = @($rules | Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Allow' }).Count; InBlock = @($rules | Where-Object { $_.Direction -eq 'Inbound' -and $_.Action -eq 'Block' }).Count; OutBlock = @($rules | Where-Object { $_.Direction -eq 'Outbound' -and $_.Action -eq 'Block' }).Count }
  $os = (Get-CimInstance Win32_OperatingSystem).Caption
  $ips = @(Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object IPAddress -notlike '127.*' | ForEach-Object IPAddress)
  $blocks = New-Object System.Collections.Generic.List[object]; $newest = $Since; $warn = $null; $evNewest = $EvSince
  # Source 1 (preferred): WFP audit events 5152 (packet dropped) / 5157 (connection blocked) in the Security log.
  # Needs: auditpol /set /subcategory:"Filtering Platform Packet Drop" /failure:enable  (+ "Filtering Platform Connection")
  $audit = ((auditpol /get '/subcategory:Filtering Platform Packet Drop' /r 2>$null | ConvertFrom-Csv).'Inclusion Setting') -match 'Failure'
  $source = if ($audit) { 'Security events 5152/5157' } else { 'pfirewall.log' }
  if ($audit) {
    $xp = if ($EvSince -gt 0) { "*[System[(EventID=5152 or EventID=5157) and EventRecordID>$EvSince]]" } else { "*[System[(EventID=5152 or EventID=5157) and TimeCreated[timediff(@SystemTime) <= $($LookbackHours * 3600000)]]]" }
    $evs = @(); try { $evs = @(Get-WinEvent -LogName Security -FilterXPath $xp -Oldest -MaxEvents 50000 -ErrorAction Stop) } catch { if ($_.Exception.Message -notmatch 'No events were found') { $warn = "Cannot read Security log: $($_.Exception.Message)" } }
    $protoName = @{ '1' = 'ICMP'; '6' = 'TCP'; '17' = 'UDP'; '58' = 'ICMPv6'; '2' = 'IGMP' }
    foreach ($e in $evs) {
      $d = @{}; foreach ($n in ([xml]$e.ToXml()).Event.EventData.Data) { $d[$n.Name] = $n.'#text' }
      $dir = if ($d.Direction -eq '%%14592') { 'RECEIVE' } elseif ($d.Direction -eq '%%14593') { 'SEND' } else { $d.Direction }
      $p = if ($protoName.ContainsKey([string]$d.Protocol)) { $protoName[[string]$d.Protocol] } else { [string]$d.Protocol }
      $blocks.Add([pscustomobject]@{ T = $e.TimeCreated.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); P = $p; S = $d.SourceAddress; D = $d.DestAddress; SP = $d.SourcePort; DP = $d.DestPort; Dir = $dir; B = ''; Pid = $d.ProcessId; App = $(if ($d.Application -and $d.Application -ne '-') { Split-Path $d.Application -Leaf } else { '' }); Why = $(if ($e.Id -eq 5152) { "Packet dropped ($($d.FilterOrigin))" } else { "Connection blocked ($($d.FilterOrigin))" }) })
      $evNewest = [int64]$e.RecordId
    }
  }
  # Source 2 (fallback): pfirewall.log DROP lines
  foreach ($path in $(if ($audit) { @() } else { $prof.Path | Sort-Object -Unique })) {
    foreach ($f in @("$path.old", $path)) {
      if (-not (Test-Path $f)) { continue }
      try {
        $fs = [IO.File]::Open($f, 'Open', 'Read', 'ReadWrite'); $sr = [IO.StreamReader]::new($fs)
        $fields = @('date','time','action','protocol','src-ip','dst-ip','src-port','dst-port','size','tcpflags','tcpsyn','tcpack','tcpwin','icmptype','icmpcode','info','path','pid')
        while ($null -ne ($line = $sr.ReadLine())) {
          if ($line.StartsWith('#Fields:')) { $fields = $line.Substring(8).Trim() -split ' '; continue }
          if ($line.StartsWith('#') -or $line.Length -lt 20) { continue }
          $p = $line -split ' '; $h = @{}; for ($i = 0; $i -lt [math]::Min($p.Count, $fields.Count); $i++) { $h[$fields[$i]] = $p[$i] }
          if ($h['action'] -ne 'DROP') { continue }
          $ts = "$($h['date']) $($h['time'])"
          if ($Since -and $ts -le $Since) { continue }
          if (-not $newest -or $ts -gt $newest) { $newest = $ts }
          $utc = ([datetime]::ParseExact($ts, 'yyyy-MM-dd HH:mm:ss', $null)).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ')
          $blocks.Add([pscustomobject]@{ T = $utc; P = $h['protocol']; S = $h['src-ip']; D = $h['dst-ip']; SP = $h['src-port']; DP = $h['dst-port']; Dir = $h['path']; B = $h['size']; Pid = $h['pid']; App = ''; Why = 'DROP (pfirewall.log)' })
        }
        $sr.Dispose(); $fs.Dispose()
      } catch { $warn = "Cannot read $f : $($_.Exception.Message)" }
    }
  }
  [pscustomobject]@{ Host = $env:COMPUTERNAME; OS = $os; IPs = $ips; Profiles = $prof; Active = $active; Rules = $ruleStats; Blocks = $blocks.ToArray(); Newest = $newest; EvNewest = $evNewest; Source = $source; Warn = $warn }
}

Write-Log '=== Firewall collection start ==='
$statePath = Join-Path $DataDir 'state.json'
$state = @{}; if (Test-Path $statePath) { (Get-Content $statePath -Raw | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $state[$_.Name] = $_.Value } }
Import-Module ActiveDirectory -WarningAction SilentlyContinue
$domain = (Get-ADDomain).DNSRoot
$computers = @(Get-ADComputer -Filter 'Enabled -eq $true' -Properties OperatingSystem, Description, IPv4Address | Sort-Object Name)
$devices = New-Object System.Collections.Generic.List[object]
$newBlocks = New-Object System.Collections.Generic.List[object]
foreach ($c in $computers) {
  $fqdn = "$($c.Name).$domain".ToLower()
  $dev = [ordered]@{ Name = $c.Name; Fqdn = $fqdn; OS = $c.OperatingSystem; Status = 'Offline'; Detail = ''; Profiles = @(); Active = @(); Rules = $null; IPs = @(); Checked = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
  try {
    $isLocal = $c.Name -eq $env:COMPUTERNAME
    if (-not $isLocal -and -not (Resolve-DnsName $fqdn -Type A -DnsOnly -ErrorAction SilentlyContinue)) { $dev.Detail = 'No DNS record (stale computer account?)'; $devices.Add([pscustomobject]$dev); continue }
    $since = [string]$state[$c.Name]; $evSince = [int64]("0" + $state["$($c.Name)|ev"])
    $r = if ($isLocal) { & $Collector $since $evSince $Hours } else { Invoke-Command -ComputerName $fqdn -ScriptBlock $Collector -ArgumentList $since, $evSince, $Hours -ErrorAction Stop }
    $dev.Status = 'Online'; $dev.OS = $r.OS; $dev.Profiles = @($r.Profiles | Select-Object Name, Enabled, In, Out, LogBlocked, SizeKB); $dev.Active = @($r.Active); $dev.Rules = $r.Rules; $dev.IPs = @($r.IPs); $dev.Source = $r.Source
    if ($r.Warn) { $dev.Detail = $r.Warn; Write-Log "$($c.Name): $($r.Warn)" 'WARN' }
    elseif ($r.Source -eq 'pfirewall.log' -and @($r.Profiles | Where-Object { $_.LogBlocked -ne 'True' }).Count) { $dev.Detail = 'Dropped-packet logging is off on some profiles' }
    if ($r.Newest) { $state[$c.Name] = $r.Newest }
    if ($r.EvNewest -gt 0) { $state["$($c.Name)|ev"] = [string]$r.EvNewest }
    foreach ($b in $r.Blocks) { $newBlocks.Add([pscustomobject]@{ H = $c.Name; T = $b.T; P = $b.P; S = $b.S; D = $b.D; SP = $b.SP; DP = $b.DP; Dir = $b.Dir; B = $b.B; Pid = $b.Pid; App = $b.App; Why = $b.Why }) }
    Write-Log "$($c.Name): online, $(@($r.Blocks).Count) new DROP line(s)"
  } catch { $dev.Detail = ($_.Exception.Message -split "`n")[0]; Write-Log "$($c.Name): $($dev.Detail)" 'WARN' }
  $devices.Add([pscustomobject]$dev)
}
# store
foreach ($g in $newBlocks | Group-Object { $_.T.Substring(0, 10) }) {
  $g.Group | ForEach-Object { $_ | ConvertTo-Json -Compress } | Add-Content (Join-Path $DataDir "blocks-$($g.Name).jsonl") -Encoding UTF8
}
ConvertTo-Json -InputObject $state | Set-Content $statePath -Encoding UTF8
ConvertTo-Json -InputObject $devices.ToArray() -Depth 6 | Set-Content (Join-Path $DataDir 'devices.json') -Encoding UTF8
Get-ChildItem $DataDir -Filter 'blocks-*.jsonl' | Where-Object { $_.BaseName -lt ('blocks-{0:yyyy-MM-dd}' -f (Get-Date).AddDays(-$RetentionDays)) } | Remove-Item -Force
Write-Log "=== Firewall collection end: $($devices.Count) devices, $($newBlocks.Count) new blocks ==="

# ---------------------------------------------------------------- report
$cut = (Get-Date).ToUniversalTime().AddHours(-$Hours).ToString('yyyy-MM-ddTHH:mm:ssZ')
$recent = @(Get-ChildItem $DataDir -Filter 'blocks-*.jsonl' | Where-Object { $_.BaseName -ge ('blocks-{0:yyyy-MM-dd}' -f (Get-Date).ToUniversalTime().AddHours(-$Hours)) } | ForEach-Object { Get-Content $_.FullName } | Where-Object { $_ } | ForEach-Object { $_ | ConvertFrom-Json } | Where-Object { $_.T -ge $cut })
$meta = [pscustomobject]@{ Generated = (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ'); Hours = $Hours; Domain = $domain; Host = $env:COMPUTERNAME; Interval = $IntervalMinutes }
$j = { param($o) ([string](ConvertTo-Json -InputObject $o -Depth 6 -Compress)) -replace '</', '<\/' }
$html = @'
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Firewall block tracker</title>
<meta http-equiv="refresh" content="300">
<link href="https://fonts.googleapis.com/css2?family=Inter+Tight:wght@600&family=Inter:wght@400;500;600&display=swap" rel="stylesheet">
<style>
/* VOICE: an operations wallboard - terse, exact, readable from across the room.
   IDEA: a rack of device faceplates, each with status lights and a 24-hour block meter.
   PICTURE: the device grid; each plate's hour strip glows red where traffic was dropped.
   COLOUR and TYPE: steel panels, black ink, alarm red for blocks; Inter Tight 600 + Inter.
   LAYOUT: headline + totals, faceplate grid, then the selected device's detail and log table. */
:root{color-scheme:light dark;--bg:light-dark(#ffffff,#16191c);--panel:light-dark(#d5dbe0,#22272c);--plate:light-dark(#eef1f3,#1d2125);--ink:light-dark(#0b0d0f,#eef1f3);--mute:light-dark(#4a535b,#9aa4ad);--line:light-dark(#c2c9cf,#343b42);--red:#e8251a;--ok:light-dark(#1b6e45,#5fd39a);--amb:#c98a00}
*{box-sizing:border-box;min-width:0}
body{margin:0;background:var(--bg);color:var(--ink);font:16px/1.5 Inter,system-ui,sans-serif;overflow-x:clip}
h1,h2,.big{font-family:"Inter Tight",Inter,sans-serif;font-weight:600}
h1{font-size:clamp(26px,3.6vw,40px);line-height:1.08;margin:0 0 6px;text-wrap:balance}h2{font-size:21px;margin:0 0 12px}
.band{padding:clamp(22px,3.5vw,48px) max(4vw,16px)}.wrap{max-width:1240px;margin:0 auto}.panel{background:var(--panel)}
.sub{color:var(--mute);margin:0}
.totals{display:flex;flex-wrap:wrap;gap:28px;margin-top:18px}.totals div{font-size:14px;color:var(--mute)}.totals b{display:block;font:600 34px/1 "Inter Tight",sans-serif;color:var(--ink)}.totals .r b{color:var(--red)}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(250px,1fr));gap:14px}
.plate{background:var(--plate);border:1px solid var(--line);padding:14px;cursor:pointer;text-align:left;color:inherit;font:inherit;display:flex;flex-direction:column;gap:10px;min-height:44px}
.plate:hover{border-color:var(--ink)}.plate.sel{outline:3px solid var(--red);outline-offset:-3px}
.plate.off{opacity:.55}
.ph{display:flex;justify-content:space-between;gap:8px;align-items:baseline}.ph b{font-size:16px;overflow-wrap:anywhere}.ph span{font-size:12px;color:var(--mute);white-space:nowrap}
.lights{display:flex;gap:6px;font-size:11px;color:var(--mute);flex-wrap:wrap}.lt{display:inline-flex;align-items:center;gap:4px}.lt i{width:9px;height:9px;border-radius:50%;background:var(--line);display:inline-block}.lt.on i{background:var(--ok)}.lt.bad i{background:var(--red)}.lt.warn i{background:var(--amb)}
.cnt{display:flex;align-items:baseline;gap:8px}.cnt .big{font-size:40px;line-height:1}.cnt.hot .big{color:var(--red)}.cnt span{font-size:13px;color:var(--mute)}
.strip{display:grid;grid-template-columns:repeat(24,1fr);gap:2px;height:28px;align-items:end}.strip i{display:block;background:var(--line);min-height:2px}.strip i.h{background:var(--red)}
.ports{font-size:12px;color:var(--mute);min-height:18px}.ports b{color:var(--ink);font-weight:600}
.note{font-size:12px;color:var(--mute)}
.det{display:grid;grid-template-columns:minmax(0,3fr) minmax(0,2fr);gap:24px;align-items:start}
.fig{position:relative;height:200px;border:1px solid var(--line);background:var(--bg)}.fig svg{position:absolute;inset:0;width:100%;height:100%}
.fig text{font:11px Inter,sans-serif;fill:var(--mute)}
.bars div{display:grid;grid-template-columns:110px minmax(0,1fr) 44px;gap:8px;align-items:center;font-size:13px;padding:3px 0}.bars .b{height:10px;background:var(--line);position:relative}.bars .b i{position:absolute;inset:0 auto 0 0;background:var(--red)}.bars em{font-style:normal;text-align:right;font-variant-numeric:tabular-nums}
.kv{display:grid;grid-template-columns:auto 1fr;gap:4px 14px;font-size:14px;margin:0 0 14px}.kv dt{color:var(--mute)}.kv dd{margin:0}
.ctl{display:flex;flex-wrap:wrap;gap:10px;align-items:center;margin:18px 0 10px}
input[type=search],select,button{font:inherit;font-size:16px;min-height:44px;padding:8px 12px;border:1px solid var(--line);background:var(--bg);color:var(--ink)}
input[type=search]{flex:1 1 240px}button{border-color:var(--ink);cursor:pointer}button.pri{background:var(--ink);color:var(--bg)}
:focus-visible{outline:3px solid var(--red);outline-offset:2px}
.tbl{max-height:60vh;overflow:auto;border:1px solid var(--line)}
table{width:100%;border-collapse:collapse;font-size:13px}th{position:sticky;top:0;background:var(--panel);text-align:left;padding:8px;white-space:nowrap}td{padding:6px 8px;border-top:1px solid var(--line);white-space:nowrap}
td.n{text-align:right;font-variant-numeric:tabular-nums}.empty{padding:24px;text-align:center;color:var(--mute);white-space:normal}
@media(max-width:800px){.det{grid-template-columns:1fr}}
</style></head><body>
<section class="band panel"><div class="wrap">
  <h1 id="head">Firewall block tracker</h1><p class="sub" id="meta"></p>
  <div class="totals" id="totals"></div>
</div></section>
<section class="band"><div class="wrap">
  <h2>Devices</h2><p class="sub" style="margin-bottom:14px">Each plate: firewall profile lights (Domain / Private / Public), drops in the window, hourly drop meter, top blocked ports. Select a plate for detail.</p>
  <div class="grid" id="grid"></div>
</div></section>
<section class="band panel" id="detail"><div class="wrap">
  <h2 id="dTitle">All devices</h2>
  <div class="det">
    <div><p class="sub" style="margin-bottom:8px">Drops per hour (local time)</p><div class="fig"><svg id="chart" role="img" aria-label="Blocked packets per hour"></svg></div></div>
    <div><dl class="kv" id="dInfo"></dl><p class="sub">Top blocked destination ports</p><div class="bars" id="dPorts"></div><p class="sub" style="margin-top:12px">Top sources</p><div class="bars" id="dSrc"></div></div>
  </div>
  <div class="ctl">
    <input type="search" id="q" placeholder="Filter by IP, port, protocol" aria-label="Filter blocks">
    <select id="fd" aria-label="Direction"><option value="">Both directions</option><option value="RECEIVE">Inbound (RECEIVE)</option><option value="SEND">Outbound (SEND)</option></select>
    <button class="pri" id="copy" type="button">Copy as CSV</button><span class="note" id="cnt"></span>
  </div>
  <div class="tbl"><table><thead><tr><th>Time</th><th>Device</th><th>Dir</th><th>Proto</th><th>Source</th><th>Src port</th><th>Destination</th><th>Dst port</th><th>Service</th><th>Process</th><th>Reason</th></tr></thead><tbody id="rows"></tbody></table></div>
</div></section>
<script>{
const DEV=__DEVICES__, BLK=__BLOCKS__, META=__META__;
const SVC={20:'FTP data',21:'FTP',22:'SSH',23:'Telnet',25:'SMTP',53:'DNS',67:'DHCP',68:'DHCP',69:'TFTP',80:'HTTP',88:'Kerberos',110:'POP3',123:'NTP',135:'RPC',137:'NetBIOS-NS',138:'NetBIOS-DGM',139:'NetBIOS-SSN',143:'IMAP',161:'SNMP',389:'LDAP',443:'HTTPS',445:'SMB',464:'Kpasswd',500:'IKE',636:'LDAPS',1433:'SQL Server',1900:'SSDP',3268:'GC',3306:'MySQL',3389:'RDP',5353:'mDNS',5355:'LLMNR',5900:'VNC',5985:'WinRM',5986:'WinRM-S',8080:'HTTP-alt',8443:'HTTPS-alt',9200:'Elasticsearch'};
const esc=s=>String(s??'').replace(/[&<>"']/g,c=>({'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]));
const $=id=>document.getElementById(id);
const st={dev:'',q:'',dir:''};
const now=Date.parse(META.Generated), H=META.Hours;
const hourIdx=t=>Math.min(H-1,Math.floor((now-Date.parse(t))/3600000));
const lt=t=>new Date(t).toLocaleString([], {month:'short',day:'numeric',hour:'2-digit',minute:'2-digit',second:'2-digit'});
const top=(arr,key,n)=>{const m=new Map();for(const b of arr){const k=key(b);m.set(k,(m.get(k)||0)+1)}return[...m].sort((a,b)=>b[1]-a[1]).slice(0,n)};
const svc=p=>SVC[p]||'';
$('meta').textContent=`${META.Domain} - last ${H} hours - updated ${lt(META.Generated)} by ${META.Host}; collector runs every ${META.Interval} min and this page reloads every 5 min.`;
const on=DEV.filter(d=>d.Status==='Online');
const tp=top(BLK,b=>b.H+' '+b.DP+'/'+b.P,1)[0];
$('head').textContent=BLK.length?`${BLK.length.toLocaleString()} packets blocked in the last ${H} hours`:`No blocked packets logged in the last ${H} hours`;
$('totals').innerHTML=[['Blocked packets',BLK.length,'r'],['Devices reporting',`${on.length} of ${DEV.length}`,''],['Offline / unreachable',DEV.length-on.length,''],['Top target',tp?`${tp[0].split(' ')[0]} :${tp[0].split(' ')[1]}`:'-','']].map(t=>`<div class="${t[2]}"><b>${esc(t[1])}</b>${esc(t[0])}</div>`).join('');
function plate(d){const bl=BLK.filter(b=>b.H===d.Name),hrs=Array(24).fill(0);
  for(const b of bl){const i=Math.floor(hourIdx(b.T)*24/H);if(i>=0&&i<24)hrs[23-i]++}
  const mx=Math.max(1,...hrs),pr=(d.Profiles||[]);
  const light=n=>{const p=pr.find(x=>x.Name===n);if(!p)return`<span class="lt"><i></i>${n}</span>`;const cls=!p.Enabled?'bad':(d.Source==='pfirewall.log'&&p.LogBlocked!=='True')?'warn':'on';return`<span class="lt ${cls}" title="${esc(n)}: firewall ${p.Enabled?'on':'OFF'}, inbound ${esc(p.In)}, source ${esc(d.Source||'-')}"><i></i>${n}</span>`};
  const tops=top(bl,b=>b.DP,3).map(([p,n])=>`<b>${esc(p)}</b>${svc(p)?' '+esc(svc(p)):''} (${n})`).join(' &middot; ');
  return`<button class="plate${d.Status!=='Online'?' off':''}${st.dev===d.Name?' sel':''}" data-n="${esc(d.Name)}" aria-pressed="${st.dev===d.Name}">
   <div class="ph"><b>${esc(d.Name)}</b><span>${esc(d.Status==='Online'?(d.IPs||[]).join(', '):'Offline')}</span></div>
   <div class="lights">${['Domain','Private','Public'].map(light).join('')}</div>
   ${d.Status==='Online'?`<div class="cnt${bl.length?' hot':''}"><span class="big">${bl.length}</span><span>drops / ${H}h</span></div>
   <div class="strip" aria-label="Hourly drops, oldest left">${hrs.map(v=>`<i class="${v?'h':''}" style="height:${v?Math.max(12,v/mx*100):8}%" title="${v} drops"></i>`).join('')}</div>
   <div class="ports">${tops||'No blocked ports'}</div>`:''}
   <div class="note">${esc(d.Detail||(d.OS||''))}</div></button>`}
function sel(){return st.dev?BLK.filter(b=>b.H===st.dev):BLK}
function chart(){const s=$('chart'),W=s.clientWidth,Hh=s.clientHeight;if(!W)return;const bl=sel(),n=H,c=Array(n).fill(0);for(const b of bl){const i=hourIdx(b.T);if(i>=0)c[n-1-i]++}
  const mx=Math.max(1,...c),pl=34,pb=22,bw=(W-pl-6)/n;let g='';
  for(const f of[0,.5,1]){const y=Hh-pb-(Hh-pb-10)*f;g+=`<line x1="${pl}" x2="${W-4}" y1="${y}" y2="${y}" stroke="var(--line)"/><text x="${pl-6}" y="${y+4}" text-anchor="end">${Math.round(mx*f)}</text>`}
  c.forEach((v,i)=>{const h=(Hh-pb-10)*v/mx;if(v)g+=`<rect x="${pl+i*bw+1}" y="${Hh-pb-h}" width="${Math.max(1,bw-2)}" height="${h}" fill="var(--red)"><title>${v} drops</title></rect>`});
  const step=W<520?8:4;for(let i=0;i<n;i+=step){const t=new Date(now-(n-1-i)*3600000);g+=`<text x="${pl+i*bw+bw/2}" y="${Hh-6}" text-anchor="middle">${t.getHours()}:00</text>`}
  s.innerHTML=g}
const ro=new ResizeObserver(chart);ro.observe($('chart'));
function bars(el,list){const mx=Math.max(1,...list.map(x=>x[1]));el.innerHTML=list.length?list.map(([k,n])=>`<div><span title="${esc(k)}">${esc(k)}</span><span class="b"><i style="width:${n/mx*100}%"></i></span><em>${n}</em></div>`).join(''):'<p class="note">None</p>'}
function detail(){const d=DEV.find(x=>x.Name===st.dev),bl=sel();
  $('dTitle').textContent=d?d.Name:'All devices';
  const info=d?[['Status',d.Status+(d.Detail?' - '+d.Detail:'')],['Block source',d.Source||'-'],['OS',d.OS||'-'],['Active network',(d.Active||[]).join(', ')||'-'],['Inbound rules',d.Rules?`${d.Rules.InAllow} allow, ${d.Rules.InBlock} block`:'-'],['Outbound block rules',d.Rules?d.Rules.OutBlock:'-'],['Default inbound',(d.Profiles||[]).map(p=>p.Name+': '+p.In).join(', ')||'-']]:[['Devices',DEV.length],['Reporting',on.length],['Blocked packets',bl.length]];
  $('dInfo').innerHTML=info.map(([k,v])=>`<dt>${esc(k)}</dt><dd>${esc(v)}</dd>`).join('');
  bars($('dPorts'),top(bl,b=>b.DP+'/'+b.P+(svc(b.DP)?' '+svc(b.DP):''),6));bars($('dSrc'),top(bl,b=>b.S,6));chart();rows()}
function filt(){const q=st.q.toLowerCase();return sel().filter(b=>(!st.dir||b.Dir===st.dir)&&(!q||[b.S,b.D,b.SP,b.DP,b.P,b.H,svc(b.DP)].join(' ').toLowerCase().includes(q))).sort((a,b)=>b.T.localeCompare(a.T))}
function rows(){const v=filt();$('cnt').textContent=`${v.length} of ${sel().length} blocks`+(v.length>500?' (newest 500 shown)':'');
  $('rows').innerHTML=v.length?v.slice(0,500).map(b=>`<tr><td>${esc(lt(b.T))}</td><td>${esc(b.H)}</td><td>${b.Dir==='RECEIVE'?'In':b.Dir==='SEND'?'Out':esc(b.Dir)}</td><td>${esc(b.P)}</td><td>${esc(b.S)}</td><td class="n">${esc(b.SP)}</td><td>${esc(b.D)}</td><td class="n">${esc(b.DP)}</td><td>${esc(svc(b.DP))}</td><td>${esc(b.App||'')}</td><td>${esc(b.Why||'')}</td></tr>`).join(''):`<tr><td colspan="11" class="empty">${BLK.length?'No blocks match this filter.':'No blocked traffic recorded yet. Each device needs WFP drop auditing (auditpol "Filtering Platform Packet Drop" = Failure) or pfirewall.log drop logging.'}</td></tr>`}
function grid(){$('grid').innerHTML=[...DEV].sort((a,b)=>(a.Status!=='Online')-(b.Status!=='Online')||BLK.filter(x=>x.H===b.Name).length-BLK.filter(x=>x.H===a.Name).length||a.Name.localeCompare(b.Name)).map(plate).join('')}
$('grid').addEventListener('click',e=>{const p=e.target.closest('.plate');if(!p)return;st.dev=st.dev===p.dataset.n?'':p.dataset.n;try{localStorage.setItem('fw.dev',st.dev)}catch{}grid();detail()});
$('q').addEventListener('input',e=>{st.q=e.target.value;rows()});$('fd').addEventListener('change',e=>{st.dir=e.target.value;rows()});
$('copy').addEventListener('click',async()=>{const csv=[['Time (UTC)','Device','Direction','Protocol','Source','SrcPort','Destination','DstPort','Service','Process','Reason'],...filt().map(b=>[b.T,b.H,b.Dir,b.P,b.S,b.SP,b.D,b.DP,svc(b.DP),b.App,b.Why])].map(r=>r.map(x=>'"'+String(x??'').replace(/"/g,'""')+'"').join(',')).join('\n');try{await navigator.clipboard.writeText(csv);$('copy').textContent='Copied'}catch{$('copy').textContent='Copy blocked'}setTimeout(()=>$('copy').textContent='Copy as CSV',1600)});
try{const s=localStorage.getItem('fw.dev');if(s&&DEV.some(d=>d.Name===s))st.dev=s}catch{}
grid();detail();
}</script></body></html>
'@
$html = $html.Replace('__DEVICES__', (& $j $devices.ToArray())).Replace('__BLOCKS__', (& $j $recent)).Replace('__META__', (& $j $meta))
$out = Join-Path $RepDir 'firewall.html'
[IO.File]::WriteAllText($out, $html, [Text.UTF8Encoding]::new($false))
"Report: $out  |  devices: $($devices.Count) ($(@($devices | Where-Object Status -eq 'Online').Count) online)  |  new blocks this run: $($newBlocks.Count)  |  blocks in last $Hours h: $($recent.Count)"

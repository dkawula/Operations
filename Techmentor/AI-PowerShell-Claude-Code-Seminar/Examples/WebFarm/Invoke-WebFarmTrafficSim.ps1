<#
  Invoke-WebFarmTrafficSim.ps1 - LAB ONLY. Generates simulated internet traffic against the Dave.AI sites so the
  Web Farm Tracker's connections map has something to show.
  Each request is a real HTTP request to the lab sites. The "internet" client address is sent in X-Forwarded-For
  (as a load balancer would), and uses only the IETF documentation ranges 192.0.2.0/24, 198.51.100.0/24 and
  203.0.113.0/24 (RFC 5737), which never belong to real hosts. Config\geoip.csv maps those ranges to cities.

  Usage:  .\Invoke-WebFarmTrafficSim.ps1 [-Requests 400] [-ScannerShare 0.12]
          .\Invoke-WebFarmTrafficSim.ps1 -InstallTask      small random burst every 5 minutes (task 'Web Farm Traffic Simulator')
          .\Invoke-WebFarmTrafficSim.ps1 -RemoveTask
#>
[CmdletBinding()]
param([int]$Requests = 400, [double]$ScannerShare = 0.12, [string]$Zone = 'daveai.lab', [switch]$InstallTask, [switch]$RemoveTask, [switch]$Burst)
$ErrorActionPreference = 'Stop'
if ($RemoveTask) { Unregister-ScheduledTask -TaskName 'Web Farm Traffic Simulator' -Confirm:$false; 'Removed.'; return }
if ($InstallTask) {
  $exe = (Get-Command pwsh.exe).Source
  $act = New-ScheduledTaskAction -Execute $exe -WorkingDirectory $PSScriptRoot -Argument "-NoProfile -NonInteractive -ExecutionPolicy Bypass -WindowStyle Hidden -File `"$PSCommandPath`" -Burst"
  $trg = New-ScheduledTaskTrigger -Once -At (Get-Date).AddMinutes(1) -RepetitionInterval (New-TimeSpan -Minutes 5)
  $set = New-ScheduledTaskSettingsSet -MultipleInstances IgnoreNew -ExecutionTimeLimit (New-TimeSpan -Minutes 10)
  $pr = New-ScheduledTaskPrincipal -UserId ([Security.Principal.WindowsIdentity]::GetCurrent().Name) -LogonType Interactive
  Register-ScheduledTask -TaskName 'Web Farm Traffic Simulator' -Action $act -Trigger $trg -Settings $set -Principal $pr -Force | Out-Null
  "Scheduled task 'Web Farm Traffic Simulator' registered: a random burst of simulated visitors every 5 minutes."; return
}
if ($Burst) { $h = (Get-Date).Hour; $Requests = Get-Random -Minimum 25 -Maximum $(if ($h -ge 8 -and $h -le 20) { 140 } else { 60 }) }

$geo = Import-Csv (Join-Path $PSScriptRoot 'Config\geoip.csv') | Where-Object Country -ne 'Internal'
# weight cities: busier markets get more legitimate visitors
$weight = @{ 'New York' = 9; 'San Francisco' = 8; 'Chicago' = 7; 'Dallas' = 5; 'Toronto' = 5; 'London' = 8; 'Berlin' = 5; 'Paris' = 5; 'Amsterdam' = 4; 'Tokyo' = 5; 'Singapore' = 4; 'Sydney' = 4; 'Mumbai' = 4; 'Sao Paulo' = 4 }
$pool = foreach ($g in $geo) { $w = if ($weight[$g.City]) { $weight[$g.City] } else { 2 }; 1..$w | ForEach-Object { $g } }
$scanHubs = @($geo | Where-Object City -in 'Amsterdam', 'Singapore', 'Dallas', 'Warsaw', 'Sao Paulo', 'Seoul')
function Get-Ip($g) { $n, $b = $g.Cidr -split '/'; $o = $n -split '\.'; "$($o[0]).$($o[1]).$($o[2]).$([int]$o[3] + (Get-Random -Minimum 1 -Maximum 31))" }

$browsers = @(
  'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Safari/537.36 Edg/131.0',
  'Mozilla/5.0 (Macintosh; Intel Mac OS X 14_6) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Safari/605.1.15',
  'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1',
  'Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0',
  'Mozilla/5.0 (Linux; Android 15; Pixel 9) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0 Mobile Safari/537.36')
$devUa = @('python-requests/2.32.3', 'node-fetch/3.3', 'Mozilla/5.0 (Windows NT; Windows NT 10.0) PowerShell/7.5', 'DaveAI-SDK/1.4 (dotnet)', 'Go-http-client/2.0')
$scanUa = @('sqlmap/1.8.11#stable (https://sqlmap.org)', 'Mozilla/5.0 (compatible; Nmap Scripting Engine)', 'Nikto/2.5.0', 'Mozilla/5.0 zgrab/0.x', 'WPScan v3.8.27', 'Mozilla/5.0 (compatible; nuclei)', 'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 Chrome/91.0 Safari/537.36')
$profiles = @(
  @{ W = 40; Host = 'www'; Https = $true; Paths = @('/', '/', '/enterprise.html', '/faq.html', '/checkout.html?plan=team', '/checkout.html?plan=starter', '/css/site.css', '/js/app.js'); UA = $browsers }
  @{ W = 22; Host = 'api'; Paths = @('/v1/models.json', '/v1/health.json', '/v1/agents.json', '/v1/models.json', '/'); UA = $devUa }
  @{ W = 18; Host = 'docs'; Paths = @('/', '/agents.html', '/v2/', '/assets/logo.svg', '/css/site.css'); UA = $browsers }
  @{ W = 12; Host = 'status'; Paths = @('/', '/history.html'); UA = $browsers + @('Mozilla/5.0 (compatible; UptimeMonitor/2.1)') }
  @{ W = 4; Host = 'intranet'; Paths = @('/', '/people.html'); UA = $browsers })     # from the internet: Windows auth -> 401
$scanPaths = @('/.env', '/wp-login.php', '/wp-admin/setup-config.php', '/.git/config', '/phpmyadmin/index.php', '/admin', '/xmlrpc.php', "/index.php?id=1%27%20OR%20%271%27=%271",
  '/cgi-bin/luci', '/server-status', '/web.config.bak', '/backup.sql', '/.aws/credentials', '/actuator/env', '/vendor/phpunit/phpunit/src/Util/PHP/eval-stdin.php', '/owa/auth/logon.aspx', '/autodiscover/autodiscover.xml', '/../../etc/passwd')

$jobs = for ($i = 0; $i -lt $Requests; $i++) {
  if ((Get-Random -Maximum 1000) / 1000 -lt $ScannerShare) {
    $g = $scanHubs | Get-Random; $hostName = @('www', 'api', 'docs', 'shop', 'status') | Get-Random
    @{ Url = "$(if ($hostName -in 'www','shop' -and (Get-Random -Maximum 2)) { 'https' } else { 'http' })://$hostName.$Zone$($scanPaths | Get-Random)"; Ip = (Get-Ip $g); UA = ($scanUa | Get-Random); Method = (@('GET', 'GET', 'GET', 'POST', 'PROPFIND') | Get-Random) }
  } elseif ((Get-Random -Maximum 100) -lt 6) {
    # internal staff on the intranet (no X-Forwarded-For, Windows sign-in)
    @{ Url = "http://intranet.$Zone$(@('/', '/people.html', '/policies.html') | Get-Random)"; Ip = $null; UA = ($browsers[0]); Method = 'GET'; Auth = $true }
  } else {
    $p = ($profiles | ForEach-Object { $pp = $_; 1..$pp.W | ForEach-Object { $pp } }) | Get-Random
    $g = $pool | Get-Random
    @{ Url = "$(if ($p.Https) { 'https' } else { 'http' })://$($p.Host).$Zone$($p.Paths | Get-Random)"; Ip = (Get-Ip $g); UA = ($p.UA | Get-Random); Method = 'GET' }
  }
}
$sw = [Diagnostics.Stopwatch]::StartNew()
$res = $jobs | ForEach-Object -ThrottleLimit 12 -Parallel {
  $j = $_; $h = @{ 'User-Agent' = $j.UA }; if ($j.Ip) { $h['X-Forwarded-For'] = $j.Ip }
  try {
    $p = @{ Uri = $j.Url; Method = $j.Method; Headers = $h; SkipCertificateCheck = $true; TimeoutSec = 10; MaximumRedirection = 0; SkipHttpErrorCheck = $true; UseBasicParsing = $true }
    if ($j.Auth) { $p.UseDefaultCredentials = $true; $p.AllowUnencryptedAuthentication = $true }
    $r = Invoke-WebRequest @p
    [int]$r.StatusCode
  } catch { 0 }
}
$sw.Stop()
"Sent $($jobs.Count) simulated requests in $([int]$sw.Elapsed.TotalSeconds)s: " + (($res | Group-Object | Sort-Object Name | ForEach-Object { "HTTP $($_.Name) x$($_.Count)" }) -join ', ')

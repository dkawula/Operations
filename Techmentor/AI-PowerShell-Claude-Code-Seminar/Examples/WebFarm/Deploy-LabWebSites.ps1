<#
  Deploy-LabWebSites.ps1 - installs IIS on a lab server and deploys the 5 Dave.AI sample websites used to test the Web Farm Tracker.
  Idempotent: re-running repairs/recreates missing pieces but never overwrites content you have changed (use -ResetContent for that).
  Runs from the jump box; everything server-side happens over PowerShell remoting (Windows PowerShell 5.1 on the server).

  Sites (host-header bindings on port 80, DNS A records in the apps.lab zone):
    shop.apps.lab      Dave.AI Store     plans and pricing        (also HTTPS 443, self-signed SNI certificate)
    api.apps.lab       Dave.AI API       static JSON API          (custom headers, CORS in web.config)
    intranet.apps.lab  Dave.AI Intranet  staff portal             (Windows authentication, anonymous off)
    docs.apps.lab      Dave.AI Docs      developer docs           (child application /v2 and virtual directory /assets)
    status.apps.lab    Dave.AI Status    service status page      (no-store cache header, default document status.html)

  Usage:  .\Deploy-LabWebSites.ps1 [-Server lab00-dc] [-DnsZone apps.lab] [-ResetContent] [-EnableAuditing]
  -EnableAuditing turns on the IIS configuration audit log and adds write/delete SACLs to the site roots,
  which is what lets the tracker answer "who" changed config and content.
#>
[CmdletBinding()]
param(
  [string]$Server = 'lab00-dc',
  [string]$DnsZone = 'apps.lab',
  [string]$BrandZone = 'daveai.lab',
  [string]$SitesRoot = 'C:\inetpub\sites',
  [string]$Release = '2026.12.11.1',
  [switch]$ResetContent,
  [switch]$EnableAuditing
)
$ErrorActionPreference = 'Stop'

$remote = {
  param($DnsZone, $BrandZone, $SitesRoot, $Release, $ResetContent, $EnableAuditing)
  $ErrorActionPreference = 'Stop'
  $out = New-Object System.Collections.Generic.List[string]
  function Say($m) { $out.Add($m) }
  $Z = $DnsZone

  # ---------------------------------------------------------------- 1. IIS role
  $features = 'Web-Server', 'Web-Common-Http', 'Web-Http-Logging', 'Web-Request-Monitor', 'Web-Http-Redirect',
              'Web-Windows-Auth', 'Web-Stat-Compression', 'Web-Mgmt-Console', 'Web-Scripting-Tools'
  $missing = @(Get-WindowsFeature $features | Where-Object InstallState -ne 'Installed')
  if ($missing.Count) {
    $r = Install-WindowsFeature -Name $missing.Name
    Say "Installed IIS features: $($missing.Name -join ', ') (restart needed: $($r.RestartNeeded))"
  } else { Say 'IIS features already installed' }
  Import-Module WebAdministration

  # ---------------------------------------------------------------- 2. HTTPS certificate for the store
  $certNames = @("shop.$Z", "shop.$BrandZone", "www.$BrandZone")
  $cert = Get-ChildItem Cert:\LocalMachine\My | Where-Object { $n = @($_.DnsNameList | ForEach-Object Unicode); $_.NotAfter -gt (Get-Date).AddDays(7) -and -not @($certNames | Where-Object { $n -notcontains $_ }).Count } | Sort-Object NotAfter -Descending | Select-Object -First 1
  if (-not $cert) {
    $cert = New-SelfSignedCertificate -DnsName $certNames -CertStoreLocation Cert:\LocalMachine\My -NotAfter (Get-Date).AddMonths(6) -FriendlyName 'Dave.AI Store (Web Farm Tracker test)'
    Say "Created self-signed certificate $($cert.Thumbprint) for $($certNames -join ', ') (expires $($cert.NotAfter.ToString('yyyy-MM-dd')))"
  }

  # DNS zone for the brand names (AD-integrated, forest-wide; this server is the lab DNS server)
  if (-not (Get-DnsServerZone -Name $BrandZone -ErrorAction SilentlyContinue)) {
    Add-DnsServerPrimaryZone -Name $BrandZone -ReplicationScope Forest
    Say "DNS: created AD-integrated zone $BrandZone (forest replication)"
  }

  # ---------------------------------------------------------------- 3. Shared look (Dave.AI)
  $css = @'
:root{color-scheme:light dark;--ink:light-dark(#10131a,#eef0f5);--mute:light-dark(#545b6b,#a3aab8);--bg:light-dark(#ffffff,#0f1117);--card:light-dark(#f3f4f8,#1a1d26);--line:light-dark(#d9dce5,#2c303c);--acc:ACCENT}
*{box-sizing:border-box}body{margin:0;font:16px/1.6 system-ui,"Segoe UI",sans-serif;background:var(--bg);color:var(--ink)}
a{color:var(--acc)}header{border-bottom:4px solid var(--acc);padding:18px 5vw;display:flex;gap:24px;align-items:center;flex-wrap:wrap}
.logo{font-weight:800;font-size:22px;letter-spacing:-.02em;color:var(--ink);text-decoration:none}.logo b{color:var(--acc)}
nav{display:flex;gap:18px;flex-wrap:wrap}nav a{color:var(--mute);text-decoration:none}nav a:hover{color:var(--ink)}
.hero{padding:56px 5vw 32px;max-width:1000px}.hero h1{font-size:clamp(30px,5vw,52px);line-height:1.08;margin:0 0 12px;letter-spacing:-.02em}.hero p{font-size:19px;color:var(--mute);max-width:60ch;margin:0}
main{padding:0 5vw 48px;max-width:1000px}.cards{display:grid;grid-template-columns:repeat(auto-fit,minmax(220px,1fr));gap:16px;margin:24px 0}
.card{background:var(--card);border:1px solid var(--line);border-radius:10px;padding:18px}.card h3{margin:0 0 6px}.price{font-size:32px;font-weight:800}
table{border-collapse:collapse;width:100%}td,th{padding:8px;border-bottom:1px solid var(--line);text-align:left}code,pre{font-family:Consolas,monospace;background:var(--card);border-radius:6px}pre{padding:14px;overflow:auto}
.up{color:#1f9d55;font-weight:700}.btn{display:inline-block;background:var(--acc);color:#fff;padding:10px 18px;border-radius:8px;text-decoration:none;font-weight:600}
footer{border-top:1px solid var(--line);padding:16px 5vw;color:var(--mute);font-size:13px}
'@
  $layout = {
    param($site, $title, $body)
    $nav = ($site.Nav | ForEach-Object { "<a href=`"$($_[1])`">$($_[0])</a>" }) -join ''
@"
<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>$title | $($site.Title)</title><link rel="stylesheet" href="/css/site.css"></head>
<body><header><a class="logo" href="/">Dave<b>.AI</b> <span style="font-weight:500">$($site.Short)</span></a><nav>$nav</nav></header>
$body
<footer>&copy; 2026 Dave.AI &middot; served by <span id="node">$env:COMPUTERNAME</span> &middot; release <span id="rel">$Release</span></footer>
<script src="/js/app.js"></script></body></html>
"@
  }

  # ---------------------------------------------------------------- 4. Site definitions and content
  $sites = @(
    @{ Name = 'DaveAI-Store'; Host = 'shop'; Aliases = @('www'); Pool = 'DaveAI-StorePool'; Accent = '#6d28d9'; Https = $true; Title = 'Dave.AI Store'; Short = 'Store'
       Nav = @(@('Plans', '/'), @('Enterprise', '/enterprise.html'), @('FAQ', '/faq.html'))
       Pages = [ordered]@{
         'index.html' = @('Plans', @"
<section class="hero"><h1>AI that does the busywork, so your team doesn't.</h1><p>Dave.AI agents read your tickets, draft your reports and keep your infrastructure honest. Pick a plan and be live in minutes.</p></section>
<main><div class="cards">
<div class="card"><h3>Starter</h3><div class="price">`$19</div><p>per user / month</p><ul><li>Dave Chat assistant</li><li>5 automations</li><li>Community support</li></ul><a class="btn" href="/checkout.html?plan=starter">Choose Starter</a></div>
<div class="card"><h3>Team</h3><div class="price">`$49</div><p>per user / month</p><ul><li>Everything in Starter</li><li>Dave Agents for IT and Ops</li><li>Unlimited automations</li><li>SSO with Entra ID</li></ul><a class="btn" href="/checkout.html?plan=team">Choose Team</a></div>
<div class="card"><h3>Enterprise</h3><div class="price">Talk to us</div><p>annual contract</p><ul><li>Private model hosting</li><li>Audit log export</li><li>99.95% SLA</li></ul><a class="btn" href="/enterprise.html">Contact sales</a></div>
</div></main>
"@)
         'enterprise.html' = @('Enterprise', @"
<section class="hero"><h1>Dave.AI Enterprise</h1><p>Private deployments, your data residency, your keys.</p></section>
<main><table><tr><th>Capability</th><th>Included</th></tr><tr><td>Dedicated tenant</td><td>Yes</td></tr><tr><td>Customer-managed keys</td><td>Yes</td></tr><tr><td>On-prem connector for Active Directory</td><td>Yes</td></tr><tr><td>24x7 support, 1 hour response</td><td>Yes</td></tr></table>
<p><a class="btn" href="mailto:sales@apps.lab">Email sales</a></p></main>
"@)
         'faq.html' = @('FAQ', @"
<section class="hero"><h1>Frequently asked questions</h1></section>
<main><h3>Can I change plans later?</h3><p>Yes. Upgrades apply immediately; downgrades apply at the next billing date.</p>
<h3>Where is my data stored?</h3><p>In the region you choose at sign-up. Enterprise customers can pin data to a single region.</p>
<h3>Do you train on my data?</h3><p>No. Customer content is never used to train Dave.AI models.</p></main>
"@)
         'checkout.html' = @('Checkout', '<section class="hero"><h1>Checkout</h1><p>This is a lab site: no payment is taken and nothing is collected.</p></section><main><p><a href="/">Back to plans</a></p></main>')
       }
       Config = @'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <system.webServer>
    <defaultDocument><files><clear /><add value="index.html" /></files></defaultDocument>
    <httpProtocol><customHeaders>
      <add name="X-Frame-Options" value="SAMEORIGIN" />
      <add name="X-Content-Type-Options" value="nosniff" />
      <add name="Strict-Transport-Security" value="max-age=31536000" />
    </customHeaders></httpProtocol>
    <staticContent><clientCache cacheControlMode="UseMaxAge" cacheControlMaxAge="1.00:00:00" /></staticContent>
  </system.webServer>
</configuration>
'@ }

    @{ Name = 'DaveAI-API'; Host = 'api'; Pool = 'DaveAI-APIPool'; Accent = '#0e7490'; Title = 'Dave.AI API'; Short = 'API'
       Nav = @(@('Overview', '/'), @('Health', '/v1/health.json'), @('Models', '/v1/models.json'))
       Pages = [ordered]@{
         'index.html' = @('API', @"
<section class="hero"><h1>Dave.AI API v1</h1><p>Read-only lab endpoints that mimic the production API surface.</p></section>
<main><table><tr><th>Endpoint</th><th>Returns</th></tr>
<tr><td><code>GET /v1/health.json</code></td><td>Service health and version</td></tr>
<tr><td><code>GET /v1/models.json</code></td><td>Available Dave models</td></tr>
<tr><td><code>GET /v1/agents.json</code></td><td>Agent catalogue</td></tr></table>
<pre>Invoke-RestMethod http://api.$Z/v1/models.json</pre></main>
"@)
       }
       Files = [ordered]@{
         'v1\health.json' = "{`"status`":`"ok`",`"service`":`"dave-api`",`"version`":`"1.4.2`",`"release`":`"$Release`"}"
         'v1\models.json' = '{"models":[{"id":"dave-large-3","context":200000,"status":"ga"},{"id":"dave-fast-3","context":128000,"status":"ga"},{"id":"dave-vision-2","context":64000,"status":"preview"}]}'
         'v1\agents.json' = '{"agents":[{"id":"it-ops","name":"Dave IT Ops","skills":["ad-health","patching","ticket-triage"]},{"id":"finance","name":"Dave Finance","skills":["invoice-match","forecast"]},{"id":"support","name":"Dave Support","skills":["kb-answer","escalation"]}]}'
       }
       Config = @'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <system.webServer>
    <defaultDocument><files><clear /><add value="index.html" /></files></defaultDocument>
    <httpProtocol><customHeaders>
      <add name="Access-Control-Allow-Origin" value="https://shop.apps.lab" />
      <add name="X-Api-Version" value="1.4.2" />
    </customHeaders></httpProtocol>
    <staticContent><remove fileExtension=".json" /><mimeMap fileExtension=".json" mimeType="application/json" /></staticContent>
  </system.webServer>
</configuration>
'@ }

    @{ Name = 'DaveAI-Intranet'; Host = 'intranet'; Pool = 'DaveAI-IntranetPool'; Accent = '#15803d'; WinAuth = $true; Title = 'Dave.AI Intranet'; Short = 'Intranet'
       Nav = @(@('Home', '/'), @('People', '/people.html'), @('Policies', '/policies.html'))
       Pages = [ordered]@{
         'index.html' = @('Home', @"
<section class="hero"><h1>Good morning, Dave.AI</h1><p>Internal news and tools. You are signed in with your claude.lab account.</p></section>
<main><div class="cards">
<div class="card"><h3>Release train R2026.12</h3><p>Code freeze Friday 15:00. Production push Monday 20:00 CST. Web farm drift check must be green before go.</p></div>
<div class="card"><h3>All-hands</h3><p>Thursday 10:00 in the Hub-East auditorium and on Teams. Topic: Dave Agents GA.</p></div>
<div class="card"><h3>IT notice</h3><p>Lab domain controller lab00-dc now also hosts the web tier for testing. Do not make manual edits under C:\inetpub\sites.</p></div>
</div></main>
"@)
         'people.html' = @('People', '<section class="hero"><h1>People directory</h1><p>Synced nightly from Active Directory (OU=SampleUsers).</p></section><main><table><tr><th>Team</th><th>Group</th></tr><tr><td>Engineering</td><td>GG-Engineering</td></tr><tr><td>Finance</td><td>GG-Finance</td></tr><tr><td>Sales</td><td>GG-Sales</td></tr><tr><td>IT</td><td>GG-IT</td></tr></table></main>')
         'policies.html' = @('Policies', '<section class="hero"><h1>Policies</h1></section><main><ul><li>Acceptable use of AI tools</li><li>Change management: every production change needs a release window</li><li>Data classification</li><li>Remote work</li></ul></main>')
       }
       Config = @'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <system.webServer>
    <defaultDocument><files><clear /><add value="index.html" /></files></defaultDocument>
    <security><requestFiltering><requestLimits maxAllowedContentLength="10485760" /></requestFiltering></security>
  </system.webServer>
</configuration>
'@ }

    @{ Name = 'DaveAI-Docs'; Host = 'docs'; Pool = 'DaveAI-DocsPool'; Accent = '#c2410c'; ChildApp = $true; Title = 'Dave.AI Docs'; Short = 'Docs'
       Nav = @(@('Get started', '/'), @('Agents', '/agents.html'), @('v2 (beta)', '/v2/'))
       Pages = [ordered]@{
         'index.html' = @('Get started', @"
<section class="hero"><h1>Build with Dave.AI</h1><p>Connect your directory, pick an agent and ship your first automation in under ten minutes.</p></section>
<main><h3>1. Install the connector</h3><pre>Install-Module DaveAI.Connector -Scope CurrentUser
Connect-DaveAI -Tenant claude.lab</pre>
<h3>2. Enable an agent</h3><pre>Enable-DaveAgent -Id it-ops -Scope 'OU=SampleUsers,DC=claude,DC=lab'</pre>
<h3>3. Watch it work</h3><p>See <a href="/agents.html">Agents</a> for what each agent can do. Logo assets live under <a href="/assets/logo.svg">/assets</a>.</p></main>
"@)
         'agents.html' = @('Agents', '<section class="hero"><h1>Agent catalogue</h1></section><main><table><tr><th>Agent</th><th>What it does</th></tr><tr><td>Dave IT Ops</td><td>AD health checks, patch reporting, ticket triage</td></tr><tr><td>Dave Finance</td><td>Invoice matching and cash forecasting</td></tr><tr><td>Dave Support</td><td>Knowledge-base answers with human escalation</td></tr></table></main>')
       }
       Config = @'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <system.webServer>
    <defaultDocument><files><clear /><add value="index.html" /></files></defaultDocument>
    <directoryBrowse enabled="false" />
    <urlCompression doStaticCompression="true" />
  </system.webServer>
</configuration>
'@ }

    @{ Name = 'DaveAI-Status'; Host = 'status'; Pool = 'DaveAI-StatusPool'; Accent = '#1f9d55'; DefaultDoc = 'status.html'; Title = 'Dave.AI Status'; Short = 'Status'
       Nav = @(@('Current', '/'), @('History', '/history.html'))
       Pages = [ordered]@{
         'status.html' = @('Current status', @"
<section class="hero"><h1>All systems operational</h1><p>Updated by the release pipeline. Release $Release.</p></section>
<main><table><tr><th>Service</th><th>Status</th><th>Uptime (90 days)</th></tr>
<tr><td>Dave.AI Store</td><td class="up">Operational</td><td>99.98%</td></tr>
<tr><td>Dave.AI API</td><td class="up">Operational</td><td>99.95%</td></tr>
<tr><td>Dave Agents</td><td class="up">Operational</td><td>99.91%</td></tr>
<tr><td>Docs</td><td class="up">Operational</td><td>100%</td></tr>
<tr><td>Intranet</td><td class="up">Operational</td><td>99.99%</td></tr></table></main>
"@)
         'history.html' = @('History', '<section class="hero"><h1>Incident history</h1></section><main><p><b>Dec 02</b> - Elevated API latency in BR-WEST (resolved in 18 min).</p><p><b>Nov 19</b> - Store checkout errors after an unplanned web.config change on one farm node (resolved in 42 min). Root cause: configuration drift between nodes.</p></main>')
       }
       Config = @'
<?xml version="1.0" encoding="UTF-8"?>
<configuration>
  <system.webServer>
    <defaultDocument><files><clear /><add value="status.html" /></files></defaultDocument>
    <httpProtocol><customHeaders><add name="Cache-Control" value="no-store" /></customHeaders></httpProtocol>
  </system.webServer>
</configuration>
'@ }
  )

  function Write-IfNeeded($path, $text) {
    $dir = Split-Path $path
    if (-not (Test-Path $dir)) { New-Item -ItemType Directory -Path $dir -Force | Out-Null }
    if ($ResetContent -or -not (Test-Path $path)) { [IO.File]::WriteAllText($path, $text, (New-Object Text.UTF8Encoding $false)); return $true }
    return $false
  }

  $ip = (Get-NetIPAddress -AddressFamily IPv4 | Where-Object { $_.IPAddress -notlike '127.*' -and $_.PrefixOrigin -ne 'WellKnown' } | Select-Object -First 1).IPAddress
  foreach ($s in $sites) {
    $root = Join-Path $SitesRoot $s.Host
    $hostName = "$($s.Host).$Z"
    $n = 0
    foreach ($p in $s.Pages.Keys) { if (Write-IfNeeded (Join-Path $root $p) (& $layout $s $s.Pages[$p][0] $s.Pages[$p][1])) { $n++ } }
    if ($s.Files) { foreach ($k in $s.Files.Keys) { if (Write-IfNeeded (Join-Path $root $k) $s.Files[$k]) { $n++ } } }
    if (Write-IfNeeded (Join-Path $root 'css\site.css') ($css -replace 'ACCENT', $s.Accent)) { $n++ }
    if (Write-IfNeeded (Join-Path $root 'js\app.js') "document.documentElement.dataset.site='$($s.Host)';`nconsole.log('Dave.AI $($s.Short) release $Release');`n") { $n++ }
    if (Write-IfNeeded (Join-Path $root 'web.config') $s.Config) { $n++ }
    if (Write-IfNeeded (Join-Path $root 'version.txt') $Release) { $n++ }
    if ($s.ChildApp) {
      $v2 = @{ Nav = @(@('v1 docs', '/'), @('v2 home', '/v2/')); Title = 'Dave.AI Docs v2'; Short = 'Docs v2' }
      if (Write-IfNeeded (Join-Path $SitesRoot 'docs-v2\index.html') ((& $layout $v2 'v2 beta' '<section class="hero"><h1>Docs v2 (beta)</h1><p>Runs as its own IIS application and app pool. Covers the streaming Agents API.</p></section>') -replace '/css/site.css', '/css/site.css')) { $n++ }
      if (Write-IfNeeded (Join-Path $SitesRoot 'docs-v2\web.config') "<?xml version=`"1.0`" encoding=`"UTF-8`"?>`n<configuration>`n  <system.webServer>`n    <defaultDocument><files><clear /><add value=`"index.html`" /></files></defaultDocument>`n  </system.webServer>`n</configuration>`n") { $n++ }
      if (Write-IfNeeded (Join-Path $SitesRoot 'shared-assets\logo.svg') '<svg xmlns="http://www.w3.org/2000/svg" width="160" height="40" viewBox="0 0 160 40"><text x="0" y="30" font-family="Segoe UI,sans-serif" font-size="30" font-weight="800">Dave<tspan fill="#6d28d9">.AI</tspan></text></svg>') { $n++ }
    }

    if (-not (Test-Path "IIS:\AppPools\$($s.Pool)")) {
      New-WebAppPool -Name $s.Pool | Out-Null
      Set-ItemProperty "IIS:\AppPools\$($s.Pool)" -Name managedRuntimeVersion -Value ''
      Set-ItemProperty "IIS:\AppPools\$($s.Pool)" -Name processModel.identityType -Value ApplicationPoolIdentity
      Say "Created app pool $($s.Pool)"
    }
    if (-not (Get-Website -Name $s.Name)) {
      New-WebSite -Name $s.Name -PhysicalPath $root -ApplicationPool $s.Pool -Port 80 -HostHeader $hostName | Out-Null
      Say "Created site $($s.Name) -> http://$hostName/ ($root)"
    }
    # host names: <host>.apps.lab, <host>.daveai.lab, plus aliases in the brand zone (www -> Store)
    $names = @($hostName, "$($s.Host).$BrandZone") + @($s.Aliases | Where-Object { $_ } | ForEach-Object { "$_.$BrandZone" })
    foreach ($hn in $names) {
      if (-not (Get-WebBinding -Name $s.Name -Protocol http -Port 80 -HostHeader $hn)) { New-WebBinding -Name $s.Name -Protocol http -Port 80 -HostHeader $hn; Say "Added http://$hn/ binding to $($s.Name)" }
      if ($s.Https) {
        $b = Get-WebBinding -Name $s.Name -Protocol https -Port 443 -HostHeader $hn
        if (-not $b) { New-WebBinding -Name $s.Name -Protocol https -Port 443 -HostHeader $hn -SslFlags 1; $b = Get-WebBinding -Name $s.Name -Protocol https -Port 443 -HostHeader $hn; Say "Added https://$hn/ binding (SNI)" }
        if ($b.certificateHash -ne $cert.Thumbprint) {
          if ($b.certificateHash) { $b.RemoveSslCertificate() }
          $b.AddSslCertificate($cert.Thumbprint, 'My'); Say "Bound certificate $($cert.Thumbprint.Substring(0,8))... to https://$hn/"
        }
      }
    }
    if ($s.WinAuth) {
      Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Location $s.Name -Filter 'system.webServer/security/authentication/anonymousAuthentication' -Name enabled -Value $false
      Set-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Location $s.Name -Filter 'system.webServer/security/authentication/windowsAuthentication' -Name enabled -Value $true
    }
    if ($s.ChildApp) {
      if (-not (Get-WebApplication -Site $s.Name -Name 'v2')) {
        if (-not (Test-Path 'IIS:\AppPools\DaveAI-DocsV2Pool')) { New-WebAppPool -Name 'DaveAI-DocsV2Pool' | Out-Null; Set-ItemProperty 'IIS:\AppPools\DaveAI-DocsV2Pool' -Name managedRuntimeVersion -Value '' }
        New-WebApplication -Site $s.Name -Name 'v2' -PhysicalPath (Join-Path $SitesRoot 'docs-v2') -ApplicationPool 'DaveAI-DocsV2Pool' | Out-Null
        Say "Created application $($s.Name)/v2 (pool DaveAI-DocsV2Pool)"
      }
      if (-not (Get-WebVirtualDirectory -Site $s.Name -Name 'assets')) {
        New-WebVirtualDirectory -Site $s.Name -Name 'assets' -PhysicalPath (Join-Path $SitesRoot 'shared-assets') | Out-Null
        Say "Created virtual directory $($s.Name)/assets"
      }
    }
    if ((Get-Website -Name $s.Name).State -ne 'Started') { Start-Website -Name $s.Name }
    if ($n) { Say "$($s.Name): wrote $n content file(s)" }

    foreach ($hn in $names) {
      $zone = if ($hn.EndsWith(".$BrandZone")) { $BrandZone } else { $Z }
      $label = $hn.Substring(0, $hn.Length - $zone.Length - 1)
      $rec = Get-DnsServerResourceRecord -ZoneName $zone -Name $label -ErrorAction SilentlyContinue
      if (-not $rec) { Add-DnsServerResourceRecordA -ZoneName $zone -Name $label -IPv4Address $ip; Say "DNS: $hn A $ip" }
      elseif ($rec.RecordType -ne 'A' -or $rec.RecordData.IPv4Address.IPAddressToString -ne $ip) { Say "DNS: $hn already exists as $($rec.RecordType) - left unchanged" }
    }
  }

  # log the client address a load balancer passes on (X-Forwarded-For) in every site's W3C log
  $cf = Get-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/sites/siteDefaults/logFile/customFields' -Name Collection
  if (-not @($cf | Where-Object logFieldName -eq 'X-Forwarded-For').Count) {
    Add-WebConfigurationProperty -PSPath 'MACHINE/WEBROOT/APPHOST' -Filter 'system.applicationHost/sites/siteDefaults/logFile/customFields' -Name '.' -Value @{ logFieldName = 'X-Forwarded-For'; sourceName = 'X-Forwarded-For'; sourceType = 'RequestHeader' }
    Say 'IIS logging: added X-Forwarded-For custom field (all sites)'
  }

  # ---------------------------------------------------------------- 5. Auditing (for "who")
  if ($EnableAuditing) {
    $log = Get-WinEvent -ListLog 'Microsoft-IIS-Configuration/Operational'
    if (-not $log.IsEnabled) { $log.IsEnabled = $true; $log.MaximumSizeInBytes = 64MB; $log.SaveChanges(); Say 'Enabled Microsoft-IIS-Configuration/Operational (event 29 = config change with user)' }
    else { Say 'IIS configuration audit log already enabled' }
    $rights = [Security.AccessControl.FileSystemRights]'WriteData, AppendData, WriteExtendedAttributes, WriteAttributes, Delete, DeleteSubdirectoriesAndFiles, ChangePermissions, TakeOwnership'
    $rule = New-Object Security.AccessControl.FileSystemAuditRule('Everyone', $rights, 'ContainerInherit, ObjectInherit', 'None', 'Success')
    $acl = Get-Acl $SitesRoot -Audit
    $has = $acl.GetAuditRules($true, $false, [Security.Principal.NTAccount]) | Where-Object { $_.IdentityReference -eq 'Everyone' -and ($_.FileSystemRights -band $rights) -eq $rights }
    if (-not $has) { $acl.AddAuditRule($rule); Set-Acl $SitesRoot $acl; Say "Added write/delete audit SACL on $SitesRoot (events 4663/4660)" }
    else { Say "Audit SACL already present on $SitesRoot" }
    $ap = (auditpol /get /subcategory:"File System" /r | ConvertFrom-Csv).'Inclusion Setting'
    if ($ap -notmatch 'Success') { auditpol /set /subcategory:"File System" /success:enable | Out-Null; Say 'Enabled File System success auditing (local policy)' }
  }

  # ---------------------------------------------------------------- 6. Smoke test (local, by host header)
  foreach ($s in $sites) {
    try { $r = Invoke-WebRequest -Uri 'http://127.0.0.1/' -Headers @{ Host = "$($s.Host).$Z" } -UseBasicParsing -UseDefaultCredentials -TimeoutSec 10; $t = if ($r.Content -match '<title>([^<]+)') { $matches[1] } else { '' }; Say ("Smoke test {0,-20} HTTP {1}  {2}" -f "$($s.Host).$Z", $r.StatusCode, $t) }
    catch { Say ("Smoke test {0,-20} FAILED: {1}" -f "$($s.Host).$Z", $_.Exception.Message) }
  }
  $out
}

Invoke-Command -ComputerName $Server -ScriptBlock $remote -ArgumentList $DnsZone, $BrandZone, $SitesRoot, $Release, $ResetContent.IsPresent, $EnableAuditing.IsPresent

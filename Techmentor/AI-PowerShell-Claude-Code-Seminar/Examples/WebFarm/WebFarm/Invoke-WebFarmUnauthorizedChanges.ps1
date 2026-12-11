<#
  Invoke-WebFarmUnauthorizedChanges.ps1 - LAB ONLY. Simulates a busy "cowboy" week on the farm: 20 changes made
  directly on the node with no change request, so the Change Control site's Unauthorized changes tab, the tracker's
  unplanned-change alerts and drift all have something realistic to show. Nothing here touches DNS, AD or the OS:
  only IIS configuration and files under C:\inetpub\sites (plus one new folder C:\inetpub\uploads).

  Before changing anything it backs up applicationHost.config (Backup-WebConfiguration) and the site content to
  C:\inetpub\backup-unauth (outside the web roots), so -Revert puts everything back exactly.

  Usage:  .\Invoke-WebFarmUnauthorizedChanges.ps1 [-Server lab00-dc] [-WhatIf]
          .\Invoke-WebFarmUnauthorizedChanges.ps1 -Revert
#>
[CmdletBinding(SupportsShouldProcess)]
param([string]$Server = 'lab00-dc', [switch]$Revert)
$ErrorActionPreference = 'Stop'
$what = if ($Revert) { 'Revert the 20 unauthorized test changes from backup' } else { 'Make 20 unauthorized test changes (IIS config + site files)' }
if (-not $PSCmdlet.ShouldProcess($Server, $what)) { return }

Invoke-Command -ComputerName $Server -ArgumentList $Revert.IsPresent -ScriptBlock {
  param($revert)
  $ErrorActionPreference = 'Stop'
  Import-Module WebAdministration
  $AH = 'MACHINE/WEBROOT/APPHOST'; $root = 'C:\inetpub\sites'; $bk = 'C:\inetpub\backup-unauth'; $cfgName = 'pre-unauthorized-test'

  if ($revert) {
    if (-not (Test-Path "$bk\sites")) { throw "No backup at $bk. Nothing to revert." }
    Restore-WebConfiguration -Name $cfgName
    $null = robocopy "$bk\sites" $root /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:1
    if ($LASTEXITCODE -ge 8) { throw "robocopy restore failed ($LASTEXITCODE)" }
    if (Test-Path 'C:\inetpub\uploads') { Remove-Item 'C:\inetpub\uploads' -Recurse -Force }
    'Restored applicationHost.config and site content from the pre-test backup.'
    return
  }

  # ---- backup (once: re-running keeps the original clean backup)
  if (-not (Test-Path "$bk\sites")) {
    New-Item -ItemType Directory $bk -Force | Out-Null
    if (Get-WebConfigurationBackup -Name $cfgName -ErrorAction SilentlyContinue) { Remove-WebConfigurationBackup -Name $cfgName }
    Backup-WebConfiguration -Name $cfgName | Out-Null
    $null = robocopy $root "$bk\sites" /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:1
    if ($LASTEXITCODE -ge 8) { throw "robocopy backup failed ($LASTEXITCODE)" }
    "Backup: applicationHost.config -> '$cfgName', content -> $bk\sites"
  } else { "Backup already exists at $bk (kept)" }

  $ctr = @{ n = 0 }
  function Do-Change([string]$desc, [scriptblock]$sb) {
    $ctr.n++
    try { & $sb; "{0,2}. OK    {1}" -f $ctr.n, $desc } catch { "{0,2}. FAIL  {1}: {2}" -f $ctr.n, $desc, $_.Exception.Message }
    Start-Sleep -Milliseconds 700   # spread the audit events out like real hands-on edits
  }
  function Edit-File($p, $from, $to) { $t = [IO.File]::ReadAllText($p); if (-not $t.Contains($from)) { throw "text not found in $p" }; [IO.File]::WriteAllText($p, $t.Replace($from, $to), [Text.UTF8Encoding]::new($false)) }

  # ---------------- content changes (picked up as File changes, attributed by Security 4663)
  Do-Change 'Store: "90% OFF" promo banner hand-edited into the home page' { Edit-File "$root\shop\index.html" '<section class="hero wrap">' '<div style="background:#f43f5e;color:#fff;text-align:center;padding:10px;font-weight:800;position:relative;z-index:5">🔥 FLASH SALE: 90% OFF ALL PLANS TODAY ONLY 🔥</div><section class="hero wrap">' }
  Do-Change 'Store: new page /promo/blackfriday.html' { New-Item -ItemType Directory "$root\shop\promo" -Force | Out-Null; Set-Content "$root\shop\promo\blackfriday.html" '<!DOCTYPE html><title>Black Friday</title><h1>Dave.AI Black Friday</h1><p>Use code DAVE90 at checkout.</p>' -Encoding UTF8 }
  Do-Change 'Store: web.config.bak backup left in the web root' { Copy-Item "$root\shop\web.config" "$root\shop\web.config.bak" -Force }
  Do-Change 'API: unreleased model "dave-experimental-4" added to /v1/models.json' { Edit-File "$root\api\v1\models.json" '{"id":"dave-vision-2"' '{"id":"dave-experimental-4","context":1000000,"status":"internal"},{"id":"dave-vision-2"' }
  Do-Change 'API: new /v1/debug.json diagnostics endpoint' { Set-Content "$root\api\v1\debug.json" '{"debug":true,"build":"local-hotfix","featureFlags":["agents-v4","unbounded-context"],"note":"temporary - remove after testing"}' -Encoding UTF8 }
  Do-Change 'Docs: agents.html deleted' { Remove-Item "$root\docs\agents.html" -Force }
  Do-Change 'Docs v2: "remove before go-live" test file' { Set-Content "$root\docs-v2\test.txt" 'test upload - remove before go-live' -Encoding UTF8 }
  Do-Change 'Intranet: people page edited (new team added)' { Edit-File "$root\intranet\people.html" '<h3>HR</h3>' '<h3>HR &amp; Shadow IT</h3>' }
  Do-Change 'Status: page changed to "Partial outage"' { Edit-File "$root\status\status.html" 'All systems<br><span class="grad">operational.</span>' 'Partial<br><span class="grad">outage.</span>' }
  Do-Change 'Shared assets: logo colours changed' { Edit-File "$root\shared-assets\logo.svg" '#8b5cf6' '#ef4444' }

  # ---------------- IIS configuration changes (picked up as Site / AppPool / Server changes, attributed by the IIS config log)
  Do-Change 'Store: X-Debug-Mode: true response header' { Add-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Store' -Filter 'system.webServer/httpProtocol/customHeaders' -Name '.' -Value @{ name = 'X-Debug-Mode'; value = 'true' } }
  Do-Change 'Store: new virtual directory /uploads -> C:\inetpub\uploads' { New-Item -ItemType Directory 'C:\inetpub\uploads' -Force | Out-Null; New-WebVirtualDirectory -Site 'DaveAI-Store' -Name 'uploads' -PhysicalPath 'C:\inetpub\uploads' | Out-Null }
  Do-Change 'Store: browser cache max-age raised from 1 hour to 7 days' { Set-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Store' -Filter 'system.webServer/staticContent/clientCache' -Name cacheControlMaxAge -Value '7.00:00:00' }
  Do-Change 'API: extra HTTP binding on port 8080' { New-WebBinding -Name 'DaveAI-API' -Protocol http -Port 8080 -HostHeader 'api.daveai.lab' }
  Do-Change 'API pool: web garden (maxProcesses 4)' { Set-ItemProperty 'IIS:\AppPools\DaveAI-APIPool' -Name processModel.maxProcesses -Value 4 }
  Do-Change 'Intranet: anonymous authentication enabled' { Set-WebConfigurationProperty -PSPath $AH -Location 'DaveAI-Intranet' -Filter 'system.webServer/security/authentication/anonymousAuthentication' -Name enabled -Value $true }
  Do-Change 'Docs: default.htm put first in the default documents' { Add-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Docs' -Filter 'system.webServer/defaultDocument/files' -AtIndex 0 -Name '.' -Value @{ value = 'default.htm' } }
  Do-Change 'Docs: upload limit raised to 1 GB' { Set-WebConfigurationProperty -PSPath 'IIS:\Sites\DaveAI-Docs' -Filter 'system.webServer/security/requestFiltering/requestLimits' -Name maxAllowedContentLength -Value 1073741824 }
  Do-Change 'Status pool: idle time-out disabled and daily recycle removed' { Set-ItemProperty 'IIS:\AppPools\DaveAI-StatusPool' -Name processModel.idleTimeout -Value '00:00:00'; Set-ItemProperty 'IIS:\AppPools\DaveAI-StatusPool' -Name recycling.periodicRestart.time -Value '00:00:00' }
  Do-Change 'Server: .bak files made downloadable (MIME map)' { Add-WebConfigurationProperty -PSPath $AH -Filter 'system.webServer/staticContent' -Name '.' -Value @{ fileExtension = '.bak'; mimeType = 'application/octet-stream' } }
}
if (-not $Revert) { "`nDone. Run .\Invoke-WebFarmTracker.ps1 (or wait for the next collection) and check the Change Control site's Unauthorized changes tab." }

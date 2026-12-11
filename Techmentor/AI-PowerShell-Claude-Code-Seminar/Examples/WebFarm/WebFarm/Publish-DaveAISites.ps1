<#
  Publish-DaveAISites.ps1 - builds the Dave.AI sites from SiteContent\ and pushes them to every farm node,
  the way a release pipeline would.
    Build:  each page fragment is wrapped in _shared\layout.html; shared CSS/JS and the site theme are added;
            {{RELEASE}} and {{NODE}} are filled in per node.
    Push:   the build is copied to the node and mirrored into C:\inetpub\sites\<site> (robocopy /MIR, so
            removed files are removed on the node too).
    Gate:   by default the push runs inside a Web Farm Tracker release window, so the tracker records it as a
            planned change. -NoReleaseWindow pushes without one (the tracker then flags it as UNPLANNED).
  Change control: with ChangeControl.Enforce on, the push needs -ChangeId of an approved change that is inside its window.
  Usage:  .\Publish-DaveAISites.ps1 -Release 2026.12.11.2 -ChangeId CHG0010001 [-Servers lab00-dc] [-Sites shop,api] [-NoReleaseWindow] [-ApproveBaseline]
#>
[CmdletBinding(SupportsShouldProcess)]
param(
  [Parameter(Mandatory)][string]$Release,
  [string[]]$Servers,
  [string[]]$Sites,
  [string]$SitesRoot = 'C:\inetpub\sites',
  [string]$ChangeId,
  [switch]$NoReleaseWindow,
  [switch]$ApproveBaseline
)
$ErrorActionPreference = 'Stop'
$Src = Join-Path $PSScriptRoot 'SiteContent'
$Tracker = Join-Path $PSScriptRoot 'Invoke-WebFarmTracker.ps1'
if (-not $Servers) { $Servers = @((Get-Content (Join-Path $PSScriptRoot 'Config\settings.json') -Raw | ConvertFrom-Json).Servers) }
$all = @(Get-ChildItem $Src -Directory | Where-Object Name -notlike '_*' | ForEach-Object Name)
if (-not $Sites) { $Sites = $all }
$layout = [IO.File]::ReadAllText((Join-Path $Src '_shared\layout.html'))
$utf8 = [Text.UTF8Encoding]::new($false)

function Build-Site($name, $node, $out) {
  $dir = Join-Path $Src $name
  $meta = if (Test-Path "$dir\site.json") { Get-Content "$dir\site.json" -Raw | ConvertFrom-Json } else { [pscustomobject]@{ Short = $name; Nav = @(); Theme = '' } }
  $base = if ($meta.Base) { $meta.Base } else { '' }
  if (Test-Path $out) { Remove-Item $out -Recurse -Force }
  New-Item -ItemType Directory "$out\css", "$out\js" -Force | Out-Null
  Copy-Item (Join-Path $Src '_shared\site.css') "$out\css\site.css"
  Copy-Item (Join-Path $Src '_shared\app.js') "$out\js\app.js"
  [IO.File]::WriteAllText("$out\css\theme.css", ":root{$($meta.Theme)}`n", $utf8)
  $nav = ($meta.Nav | ForEach-Object { $h = $_[1]; if ($h -like '/*' -and $base) { $h = $base + $h.Substring(1) }; "<a href=`"$h`">$($_[0])</a>" }) -join ''
  foreach ($f in Get-ChildItem $dir -Recurse -File | Where-Object Name -ne 'site.json') {
    $rel = $f.FullName.Substring($dir.Length + 1)
    $dest = Join-Path $out $rel; New-Item -ItemType Directory (Split-Path $dest) -Force | Out-Null
    if ($f.Extension -in '.html', '.json', '.config', '.txt', '.svg', '.css', '.js') {
      $t = [IO.File]::ReadAllText($f.FullName)
      if ($f.Extension -eq '.html' -and $t -match '^\s*<!--title:\s*(.+?)-->') {
        $title = $matches[1]; $body = $t.Substring($matches[0].Length).Trim()
        $t = $layout.Replace('{{BODY}}', $body).Replace('{{TITLE}}', $title).Replace('{{NAV}}', $nav).Replace('{{SHORT}}', $meta.Short).Replace('{{BASE}}', $base)
      }
      [IO.File]::WriteAllText($dest, $t.Replace('{{RELEASE}}', $Release).Replace('{{NODE}}', $node), $utf8)
    } else { Copy-Item $f.FullName $dest }
  }
  [IO.File]::WriteAllText("$out\version.txt", $Release, $utf8)
}

$opened = $false
if (-not $NoReleaseWindow -and $PSCmdlet.ShouldProcess('Web Farm Tracker', "Open release window $Release")) { & $Tracker -BeginRelease "R$Release site push" -ReleaseMinutes 60 -ChangeId $ChangeId | Write-Host; $opened = $true }
try {
  foreach ($srv in $Servers) {
    $stage = Join-Path $env:TEMP "daveai-build\$srv"
    foreach ($s in $Sites) { Build-Site $s $srv (Join-Path $stage $s) }
    if (-not $PSCmdlet.ShouldProcess($srv, "Push $($Sites -join ', ') (release $Release)")) { continue }
    $sess = New-PSSession -ComputerName $srv
    try {
      $remoteStage = Invoke-Command -Session $sess { $p = Join-Path $env:TEMP 'daveai-push'; if (Test-Path $p) { Remove-Item $p -Recurse -Force }; New-Item -ItemType Directory $p | Out-Null; $p }
      Copy-Item -Path (Join-Path $stage '*') -Destination $remoteStage -ToSession $sess -Recurse -Force
      Invoke-Command -Session $sess -ArgumentList $remoteStage, $SitesRoot, $Sites {
        param($stage, $root, $sites)
        foreach ($s in $sites) {
          $dest = Join-Path $root $s
          $null = robocopy (Join-Path $stage $s) $dest /MIR /NFL /NDL /NJH /NJS /NP /R:2 /W:1
          if ($LASTEXITCODE -ge 8) { throw "robocopy to $dest failed ($LASTEXITCODE)" }
          "  $s -> $dest ($(@(Get-ChildItem $dest -Recurse -File).Count) files)"
        }
        Remove-Item $stage -Recurse -Force
      } | Write-Host
    } finally { Remove-PSSession $sess }
    Write-Host "Pushed release $Release to $srv"
  }
} finally {
  if ($opened) { & $Tracker -EndRelease | Write-Host }
}
if (-not $WhatIfPreference) {
  & $Tracker | Write-Host
  if ($ApproveBaseline) { & $Tracker -ApproveBaseline -Confirm:$false | Write-Host }
}

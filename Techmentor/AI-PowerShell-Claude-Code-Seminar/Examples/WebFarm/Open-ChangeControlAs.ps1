<#
  Open-ChangeControlAs.ps1 - opens the Change Control site in Edge running as another AD account, e.g. a CAB approver.
  Separation of duties means the person who raised a change cannot approve it; this lets you sign in as the approver
  on the same machine. Edge runs with its own profile for that account, and the site identifies it by Windows sign-in.
  Usage:  .\Open-ChangeControlAs.ps1 [-User CLAUDE\cab.approver] [-Port 8088]      (asks for the password)
#>
param([string]$User = 'CLAUDE\cab.approver', [int]$Port = 8088)
$edge = @("${env:ProgramFiles(x86)}\Microsoft\Edge\Application\msedge.exe", "$env:ProgramFiles\Microsoft\Edge\Application\msedge.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if (-not $edge) { throw 'Microsoft Edge was not found.' }
$cred = Get-Credential -UserName $User -Message "Sign in to Change Control as"
$prof = Join-Path $env:PUBLIC ("EdgeCC-" + ($User -replace '[\\@]', '_'))
New-Item -ItemType Directory $prof -Force | Out-Null
icacls $prof /grant "$($cred.UserName):(OI)(CI)M" | Out-Null
Start-Process $edge -Credential $cred -WorkingDirectory $env:SystemRoot -ArgumentList "--user-data-dir=`"$prof`"", '--auth-server-allowlist=localhost', '--no-first-run', "http://localhost:$Port/change#approvals"
"Opened Change Control as $($cred.UserName)."

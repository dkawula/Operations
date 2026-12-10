# Runs AS THE USER (not admin): once at build time for claude\labadmin, then at every logon for anyone.
# Idempotent and quick when there's nothing to do. Writes what it did to C:\ClassroomLab\logs\profile-<user>.json.
#  1. Claude Code, with the official native installer (it installs per user, into ~\.local\bin)
#  2. Git name/email, so commits work
#  3. The seminar repos in $HOME\Seminar, at the pinned commits, on a branch called workshop
#  4. A "Seminar" shortcut on the desktop: PowerShell 7 in $HOME\Seminar
$ErrorActionPreference = 'Continue'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$status = [ordered]@{ user = "$env:USERDOMAIN\$env:USERNAME"; time = (Get-Date).ToString('o') }
try { Start-Transcript -Path "C:\ClassroomLab\logs\profile-$env:USERNAME.log" -Append | Out-Null } catch { }   # evidence if anything goes wrong
$env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')

# 1. Claude Code
$bin = Join-Path $HOME '.local\bin'
if (Test-Path (Join-Path $bin 'claude.exe')) { $status['Claude Code'] = 'present' }
else {
    try {
        $installer = Join-Path $env:TEMP 'claude-install.ps1'
        Invoke-WebRequest -Uri 'https://claude.ai/install.ps1' -OutFile $installer -UseBasicParsing   # download, then run: no Invoke-Expression
        & $installer *> (Join-Path $env:TEMP 'claude-install.log')
        $status['Claude Code'] = if (Test-Path (Join-Path $bin 'claude.exe')) { 'installed' } else { 'FAILED: see %TEMP%\claude-install.log' }
    }
    catch { $status['Claude Code'] = 'FAILED: ' + $_.Exception.Message }
}
$userPath = [Environment]::GetEnvironmentVariable('Path', 'User')
if (-not $userPath) { $userPath = '' }
if ($userPath -notlike "*$bin*") { [Environment]::SetEnvironmentVariable('Path', (@($userPath.TrimEnd(';'), $bin) | Where-Object { $_ }) -join ';', 'User') }

# 2. Git identity
$git = 'C:\Program Files\Git\cmd\git.exe'
if (Test-Path $git) {
    if (-not (& $git config --global user.name)) { & $git config --global user.name "$env:USERNAME on $env:COMPUTERNAME" }
    if (-not (& $git config --global user.email)) { & $git config --global user.email ("$env:USERNAME@" + "$env:USERDNSDOMAIN".ToLower()) }
}

# 3. Repos
$sem = Join-Path $HOME 'Seminar'
New-Item -ItemType Directory -Path $sem -Force | Out-Null
if ((Test-Path $git) -and (Test-Path 'C:\ClassroomLab\repos.txt')) {
    foreach ($line in Get-Content 'C:\ClassroomLab\repos.txt') {
        $name, $url, $ref = $line -split '\|'
        $dir = Join-Path $sem $name
        if (Test-Path (Join-Path $dir '.git')) { $status["Repo $name"] = 'present'; continue }
        & $git clone --quiet $url $dir 2>$null
        if ($LASTEXITCODE -ne 0) { $status["Repo $name"] = "FAILED: git clone exit $LASTEXITCODE"; continue }
        if ($ref) { & $git -C $dir switch --quiet -c workshop $ref 2>$null }
        $status["Repo $name"] = if ($ref) { "cloned at $ref" } else { 'cloned' }
    }
}
else { $status['Repos'] = 'FAILED: Git not installed yet' }

# 4. Desktop shortcut
try {
    $lnk = Join-Path ([Environment]::GetFolderPath('Desktop')) 'Seminar.lnk'
    if (-not (Test-Path $lnk)) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($lnk)
        $s.TargetPath = 'C:\Program Files\PowerShell\7\pwsh.exe'
        $s.Arguments = "-NoExit -WorkingDirectory `"$sem`""
        $s.WorkingDirectory = $sem
        $s.Save()
    }
    $status['Shortcut'] = 'present'
}
catch { $status['Shortcut'] = 'FAILED: ' + $_.Exception.Message }

try { $status | ConvertTo-Json | Set-Content -Path "C:\ClassroomLab\logs\profile-$env:USERNAME.json" -Encoding UTF8 } catch { Write-Warning "Could not write the profile result: $($_.Exception.Message)" }
try { Stop-Transcript | Out-Null } catch { }

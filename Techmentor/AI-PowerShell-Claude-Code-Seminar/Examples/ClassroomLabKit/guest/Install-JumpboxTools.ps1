# Runs INSIDE labNN-jump as SYSTEM after the domain join. Idempotent: anything already installed is skipped.
# Installs everything the seminar uses, then runs Initialize-MyProfile.ps1 AS claude\labadmin (Claude Code is a
# per-user install) and registers it to run at every user's logon, so any account gets the same setup.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'          # Invoke-WebRequest is many times faster without the progress bar
if (-not $DomainName -or -not $LabPassword) { throw 'Run this through Invoke-ClassroomGuestScript, which supplies the values.' }
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$root = 'C:\ClassroomLab'
$dl = Join-Path $root 'downloads'
New-Item -ItemType Directory -Path $dl, "$root\logs" -Force | Out-Null
Start-Transcript -Path "$root\logs\4-install-tools.log" -Append | Out-Null
$tools = [ordered]@{}

function Install-Step {
    param([string]$Name, [scriptblock]$Test, [scriptblock]$Install)
    try {
        if (& $Test) { $tools[$Name] = 'present'; return }
        & $Install
        $tools[$Name] = if (& $Test) { 'installed' } else { 'installed (check failed)' }
    }
    catch {
        $m = $_.Exception.Message -replace '\s+', ' '
        $tools[$Name] = 'FAILED: ' + $m.Substring(0, [Math]::Min(100, $m.Length))
    }
}
function Get-Download([string]$Url, [string]$FileName) {
    $path = Join-Path $dl $FileName
    Invoke-WebRequest -Uri $Url -OutFile $path -UseBasicParsing
    $path
}
function Invoke-Installer([string]$Path, [string]$Arguments) {
    $p = if ($Path -like '*.msi') { Start-Process msiexec.exe -ArgumentList "/i `"$Path`" /qn /norestart $Arguments" -Wait -PassThru }
    else { Start-Process -FilePath $Path -ArgumentList $Arguments -Wait -PassThru }
    if ($p.ExitCode -notin 0, 3010) { throw "$(Split-Path $Path -Leaf) exit code $($p.ExitCode)" }
}
function Get-PowerShellMsiUrl {
    # PowerShell 7.7 and later ship MSIX only, no MSI, and MSIX can't be installed for all users by SYSTEM.
    # 7.6 is the LTS line and still ships an MSI, so take the newest stable 7.6.x that has a win-x64 MSI.
    # Assign first, then pipe: Windows PowerShell 5.1 passes a JSON array down the pipeline as ONE object.
    $rels = Invoke-RestMethod -Uri 'https://api.github.com/repos/PowerShell/PowerShell/releases?per_page=50' -UseBasicParsing
    foreach ($r in ($rels | Where-Object { -not $_.prerelease -and $_.tag_name -like 'v7.6.*' } | Sort-Object { [datetime]$_.published_at } -Descending)) {
        $u = ($r.assets | Where-Object { $_.name -match 'win-x64\.msi$' } | Select-Object -First 1).browser_download_url
        if ($u) { return $u }
    }
    throw 'No PowerShell 7.6 win-x64 MSI found in the GitHub releases'
}
function Get-GitHubAsset([string]$Repo, [string]$Pattern) {
    $r = Invoke-RestMethod -Uri "https://api.github.com/repos/$Repo/releases/latest" -UseBasicParsing
    $u = ($r.assets | Where-Object { $_.name -match $Pattern } | Select-Object -First 1).browser_download_url
    if (-not $u) { throw "No asset matching $Pattern in $Repo" }
    $u
}

# Machine settings: scripts can run, long paths work, no first-run wizards in the way of sign-in.
# run-command itself runs us with a Process-scope Bypass, so Set-ExecutionPolicy saves RemoteSigned for the machine
# and then reports 'overridden by a more specific scope'. That is expected here: keep going.
try { Set-ExecutionPolicy -ExecutionPolicy RemoteSigned -Scope LocalMachine -Force -ErrorAction Stop }
catch { if ($_.FullyQualifiedErrorId -notlike 'ExecutionPolicyOverride*') { throw } }
Set-ItemProperty -Path 'HKLM:\SYSTEM\CurrentControlSet\Control\FileSystem' -Name LongPathsEnabled -Value 1
foreach ($k in @(@{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\OOBE'; N = 'DisablePrivacyExperience' },
                 @{ P = 'HKLM:\SOFTWARE\Policies\Microsoft\Edge'; N = 'HideFirstRunExperience' })) {
    New-Item -Path $k.P -Force | Out-Null
    Set-ItemProperty -Path $k.P -Name $k.N -Value 1 -Type DWord
}

Install-Step 'PowerShell 7' { Test-Path 'C:\Program Files\PowerShell\7\pwsh.exe' } {
    Invoke-Installer (Get-Download (Get-PowerShellMsiUrl) 'pwsh.msi') 'ADD_PATH=1 REGISTER_MANIFEST=1 ADD_EXPLORER_CONTEXT_MENU_OPENPOWERSHELL=1'
}
Install-Step 'Git' { Test-Path 'C:\Program Files\Git\cmd\git.exe' } {
    Invoke-Installer (Get-Download (Get-GitHubAsset 'git-for-windows/git' '^Git-[\d.]+-64-bit\.exe$') 'git.exe') '/VERYSILENT /NORESTART /NOCANCEL /SP- /SUPPRESSMSGBOXES'
}
Install-Step 'VS Code' { Test-Path 'C:\Program Files\Microsoft VS Code\Code.exe' } {
    Invoke-Installer (Get-Download 'https://update.code.visualstudio.com/latest/win32-x64/stable' 'vscode.exe') '/VERYSILENT /NORESTART /MERGETASKS=!runcode,addcontextmenufiles,addcontextmenufolders,addtopath'
}
Install-Step 'Node.js LTS' { Test-Path 'C:\Program Files\nodejs\node.exe' } {
    $index = Invoke-RestMethod -Uri 'https://nodejs.org/dist/index.json' -UseBasicParsing   # assign first: see Get-PowerShellMsiUrl
    $v = ($index | Where-Object { $_.lts } | Select-Object -First 1).version
    if ($v -notmatch '^v\d+\.\d+\.\d+$') { throw "Unexpected Node.js version '$v'" }
    Invoke-Installer (Get-Download "https://nodejs.org/dist/$v/node-$v-x64.msi" 'node.msi') ''
}
Install-Step 'Python 3.12' { Test-Path 'C:\Program Files\Python312\python.exe' } {
    Invoke-Installer (Get-Download 'https://www.python.org/ftp/python/3.12.10/python-3.12.10-amd64.exe' 'python.exe') '/quiet InstallAllUsers=1 PrependPath=1 Include_test=0'
}
Install-Step 'Azure CLI' { Test-Path 'C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.cmd' } {
    Invoke-Installer (Get-Download 'https://aka.ms/installazurecliwindowsx64' 'azcli.msi') ''
}
Install-Step 'RSAT AD PowerShell' { (Get-WindowsCapability -Online -Name 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0').State -eq 'Installed' } {
    Add-WindowsCapability -Online -Name 'Rsat.ActiveDirectory.DS-LDS.Tools~~~~0.0.1.0' | Out-Null
}
Install-Step 'Pester 5.6.1' { Get-Module -ListAvailable -Name Pester | Where-Object { $_.Version -eq [version]'5.6.1' } } {
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force -Scope AllUsers | Out-Null
    Set-PSRepository -Name PSGallery -InstallationPolicy Trusted
    Install-Module -Name Pester -RequiredVersion 5.6.1 -Scope AllUsers -Force -SkipPublisherCheck -AllowClobber
}
Install-Step 'PSScriptAnalyzer' { Get-Module -ListAvailable -Name PSScriptAnalyzer } {
    Install-Module -Name PSScriptAnalyzer -Scope AllUsers -Force
}

# Git: the repos live in each user's own profile; a throwaway lab doesn't need the ownership check.
$git = 'C:\Program Files\Git\cmd\git.exe'
if (Test-Path $git) { & $git config --system --replace-all safe.directory '*' ; & $git config --system core.longpaths true }

# Claude Code installs per user into ~\.local\bin and adds that to the user's PATH. But a window opened from a desktop
# that was already running when PATH changed (the very first sign-in) still has the old PATH, so 'claude' isn't found.
# Fix for every user and every PowerShell window: an all-users profile that adds ~\.local\bin when it's missing.
$pathFix = @'
# ClassroomLab: Claude Code lives in ~\.local\bin (per user). Add it if this window's PATH predates the install.
$clabBin = Join-Path $HOME '.local\bin'
if ((Test-Path $clabBin) -and (($env:Path -split ';') -notcontains $clabBin)) { $env:Path = $env:Path.TrimEnd(';') + ';' + $clabBin }
'@
$pathFixDone = 0
foreach ($pp in @('C:\Program Files\PowerShell\7\profile.ps1', "$env:windir\System32\WindowsPowerShell\v1.0\profile.ps1")) {
    if (-not (Test-Path (Split-Path $pp -Parent))) { continue }
    if ((Test-Path $pp) -and (Select-String -LiteralPath $pp -SimpleMatch 'ClassroomLab: Claude Code' -Quiet)) { $pathFixDone++; continue }
    Add-Content -LiteralPath $pp -Value $pathFix -Encoding UTF8
    $pathFixDone++
}
$tools['claude on PATH in every PowerShell'] = "all-users profile ($pathFixDone of 2)"

# Per-user setup (Claude Code + repos + shortcut). Initialize-MyProfile.ps1 was dropped into C:\ClassroomLab by the host.
($Repos -split ';') | Where-Object { $_ } | Set-Content -Path "$root\repos.txt" -Encoding ascii
& icacls.exe "$root\logs" /grant '*S-1-5-32-545:(OI)(CI)M' | Out-Null       # Users may write their own profile log
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument "-NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File $root\Initialize-MyProfile.ps1"
$runAs = "$NetbiosName\$AdminUser"
try {
    Register-ScheduledTask -TaskName 'ClassroomLab-FirstProfile' -Action $action -User $runAs -Password $LabPassword -RunLevel Limited -Force | Out-Null
    Start-ScheduledTask -TaskName 'ClassroomLab-FirstProfile'
    $profileLog = "$root\logs\profile-$AdminUser.json"
    $deadline = (Get-Date).AddMinutes(20)
    do { Start-Sleep -Seconds 10; $state = (Get-ScheduledTask -TaskName 'ClassroomLab-FirstProfile').State }
    while ("$state" -in 'Running', 'Queued' -and (Get-Date) -lt $deadline)
    for ($i = 0; $i -lt 6 -and -not (Test-Path $profileLog); $i++) { Start-Sleep -Seconds 5 }   # the result file can land just after
    if (Test-Path $profileLog) {
        $p = Get-Content $profileLog -Raw | ConvertFrom-Json
        foreach ($prop in $p.PSObject.Properties) { if ($prop.Name -notin 'user', 'time') { $tools["$($prop.Name) ($runAs)"] = $prop.Value } }
    }
    else {
        $info = Get-ScheduledTaskInfo -TaskName 'ClassroomLab-FirstProfile' -ErrorAction SilentlyContinue
        $tools["Profile ($runAs)"] = 'no result yet (task result 0x{0:X}, see C:\ClassroomLab\logs\profile-{1}.log): it runs again at first sign-in' -f [int64]$info.LastTaskResult, $AdminUser
    }
}
catch { $tools["Profile ($runAs)"] = 'FAILED: ' + $_.Exception.Message }
finally {
    # Unregistering a task that's still running can cut the install off half way: leave a running one alone (it never runs again).
    if ((Get-ScheduledTask -TaskName 'ClassroomLab-FirstProfile' -ErrorAction SilentlyContinue).State -ne 'Running') {
        Unregister-ScheduledTask -TaskName 'ClassroomLab-FirstProfile' -Confirm:$false -ErrorAction SilentlyContinue
    }
}

# Same script for EVERY user at every logon (fast when there is nothing to do): .\labadmin gets it too.
$logon = New-ScheduledTaskTrigger -AtLogOn
$users = New-ScheduledTaskPrincipal -GroupId 'BUILTIN\Users' -RunLevel Limited
try { Register-ScheduledTask -TaskName 'ClassroomLab-Profile' -Action $action -Trigger $logon -Principal $users -Force | Out-Null; $tools['Profile at every sign-in'] = 'registered' }
catch { $tools['Profile at every sign-in'] = 'FAILED: ' + $_.Exception.Message }

try { Stop-Transcript | Out-Null } catch { }
Remove-Item -LiteralPath $PSCommandPath -Force -ErrorAction SilentlyContinue
$failed = @($tools.Values | Where-Object { "$_" -like 'FAILED*' }).Count
'CLABRESULT:' + (@{ ok = $true; state = "tools done, $failed failed"; tools = $tools } | ConvertTo-Json -Compress -Depth 3)

<#
.SYNOPSIS
    Simulates every lab step that changes something, with -WhatIf, against FAKE Azure, Graph, AD and Hyper-V.
.DESCRIPTION
    Nothing here can touch a real system. Before any kit loads, this script defines stand-in functions
    for az, the Graph SDK, the AD module, WinRM/CIM and Hyper-V. PowerShell runs a function before a
    cmdlet or an exe of the same name, so every call a kit makes lands in a stand-in that prints
    [SIM] and returns made-up data. On top of that, every changing step runs with -WhatIf.

    What you see for each step:
      What if: ...   the kit's own -WhatIf message: what it WOULD change
      [SIM] ...      a read the kit made (against the fake) to work out what to change
      REFUSED ...    a guardrail stopped the step, which is the point of that step

    Run it from anywhere:  ./Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1
    One kit only:          ./Examples/WhatIf-Tour/Invoke-WhatIfTour.ps1 -Kit AzLabKit
.EXAMPLE
    ./Invoke-WhatIfTour.ps1
#>
[CmdletBinding()]
param(
    [ValidateSet('All', 'HealthReportKit', 'RunbookKit', 'ConnectKit', 'IntuneDeviceKit', 'AzLabKit', 'AppRegKit', 'DemoLabKit', 'LegalHoldKit')]
    [string]$Kit = 'All'
)
$ErrorActionPreference = 'Stop'
$examples = Split-Path -Path $PSScriptRoot -Parent
$work = Join-Path ([IO.Path]::GetTempPath()) ("whatif-tour-" + [guid]::NewGuid().ToString('N').Substring(0, 8))
$null = New-Item -Path $work -ItemType Directory

function Show-Step([string]$Title) { Write-Host "`n--- $Title" -ForegroundColor Cyan }
function Show-Kit([string]$Name, [string]$Lab) { Write-Host "`n================ $Name ($Lab) ================" -ForegroundColor Yellow }
function Sim([string]$Text) { Write-Host "  [SIM] $Text" -ForegroundColor DarkGray }
function Try-Step([scriptblock]$Block) {
    try { & $Block } catch { Write-Host "  REFUSED: $($_.Exception.Message -replace '^REFUSED:\s*', '')" -ForegroundColor Green }
}

# ---------------------------------------------------------------- stand-ins (the fake world)
$global:SimSubscription = 'Training Lab Sub'
$global:SimRgExists = $false
$global:SimRgTags = $null

function global:az {
    $line = $args -join ' '
    Sim "az $(($line -replace ' --only-show-errors --output json', ''))"
    $global:LASTEXITCODE = 0
    switch -Regex ($line) {
        '^account show' { return (@{ name = $global:SimSubscription; id = '00000000-0000-0000-0000-000000000001'; tenantId = '00000000-0000-0000-0000-000000000000'; user = @{ name = 'you@lab.example'; type = 'user' } } | ConvertTo-Json -Depth 4) }
        '^group exists' { return ($global:SimRgExists | ConvertTo-Json) }
        '^group show' { return (@{ name = 'rg-seminar-lab'; tags = $global:SimRgTags } | ConvertTo-Json -Depth 4) }
        '^lock list' { return '[]' }
        '^network vnet list' { return '[{"name":"vnet-seminar-lab","virtualNetworkPeerings":[]}]' }
        '^resource list' { return '[{"name":"lab-srv01"},{"name":"vnet-seminar-lab"},{"name":"lab-srv01NSG"}]' }
        default { Write-Host "  WRITE-GOT-THROUGH: a write reached az." -ForegroundColor Red; return '{}' }
    }
}
function global:Invoke-RestMethod { Sim "Invoke-RestMethod $($args -join ' ')"; Write-Host '  WRITE-GOT-THROUGH: a real API call was attempted.' -ForegroundColor Red }
function global:Test-WSMan { param($ComputerName, $ErrorAction) Sim "Test-WSMan $ComputerName"; if ($ComputerName -eq 'dc02') { throw 'WinRM cannot complete the operation' }; $true }
function global:Get-CimInstance {
    param($ClassName, $ComputerName, $Filter, $ErrorAction, $OperationTimeoutSec)
    Sim "Get-CimInstance $ClassName on $ComputerName (one query for every service)"
    'NTDS', 'DNS', 'Netlogon', 'W32Time' | ForEach-Object { [pscustomobject]@{ Name = $_; State = 'Running' } }
    [pscustomobject]@{ Name = 'DFSR'; State = 'Stopped' }
}
function global:Send-MgUserMail { Sim 'Send-MgUserMail'; Write-Host '  WRITE-GOT-THROUGH: mail was sent.' -ForegroundColor Red }
function global:Get-ADComputer {
    Sim 'Get-ADComputer (enabled, no logon for 90 days)'
    1..3 | ForEach-Object { [pscustomobject]@{ DistinguishedName = "CN=OLD-PC$_,OU=Workstations,DC=lab,DC=local"; Name = "OLD-PC$_"; LastLogonDate = (Get-Date).AddDays(-200) } }
}
foreach ($w in 'Disable-ADAccount', 'Enable-ADAccount', 'Set-ADComputer', 'Stop-VM', 'Start-VM', 'New-MgApplication', 'Update-MgApplication',
    'New-MgServicePrincipal', 'Remove-MgApplication', 'Sync-MgDeviceManagementManagedDevice', 'Invoke-MgRetireDeviceManagementManagedDevice',
    'Clear-MgDeviceManagementManagedDevice', 'Lock-MgDeviceManagementManagedDeviceRemote') {
    New-Item -Path "function:global:$w" -Force -Value ([scriptblock]::Create("Write-Host '  WRITE-GOT-THROUGH: $w ran.' -ForegroundColor Red")) | Out-Null
}
# Exchange Online and raw Graph, for LegalHoldKit (reads return a fake mailbox; writes are caught)
function global:Get-Mailbox {
    param($Identity, $ErrorAction)
    Sim "Get-Mailbox $Identity"
    [pscustomobject]@{ UserPrincipalName = $Identity; PrimarySmtpAddress = $Identity; LitigationHoldEnabled = $false; InPlaceHolds = @()
        ForwardingSmtpAddress = 'smtp:drop@freemail.example'; ForwardingAddress = $null; DeliverToMailboxAndForward = $false }
}
function global:Set-Mailbox { Write-Host '  WRITE-GOT-THROUGH: Set-Mailbox ran.' -ForegroundColor Red }
function global:Get-MailboxPermission { param($Identity) Sim "Get-MailboxPermission $Identity"; [pscustomobject]@{ User = 'LAB\sam'; AccessRights = 'FullAccess'; IsInherited = $false } }
function global:Get-RecipientPermission { param($Identity) Sim "Get-RecipientPermission $Identity"; @() }
function global:Invoke-MgGraphRequest {
    param($Method, $Uri, $Body, $ContentType, $OutputType)
    $short = $Uri -replace '^https://graph.microsoft.com/v1.0', ''
    if ($Method -eq 'POST' -and $Uri -notmatch 'auditLog/queries$') { Write-Host "  WRITE-GOT-THROUGH: Graph POST $short" -ForegroundColor Red; return [pscustomobject]@{ id = 'x' } }
    Sim "Graph $Method $(($short -split '\?')[0])"
    switch -Regex ($Uri) {
        'messageRules' { [pscustomobject]@{ value = @([pscustomobject]@{ displayName = '.'; actions = [pscustomobject]@{ forwardTo = @([pscustomobject]@{ emailAddress = [pscustomobject]@{ address = 'drop@freemail.example' } }) } }) } }
        'signIns' { [pscustomobject]@{ value = @([pscustomobject]@{ status = [pscustomobject]@{ errorCode = 0 }; clientAppUsed = 'IMAP4'; authenticationRequirement = 'singleFactorAuthentication'; location = [pscustomobject]@{ countryOrRegion = 'NL' } }) } }
        'auditLog/queries$' { [pscustomobject]@{ id = 'q1'; status = 'succeeded' } }
        '/records' { [pscustomobject]@{ value = @([pscustomobject]@{ operation = 'New-InboxRule'; clientIp = '203.0.113.9' }) } }
        default { [pscustomobject]@{ value = @() } }
    }
}
function global:Connect-MgGraph { Sim "Connect-MgGraph $($args -join ' ')" }
function global:Get-MgContext { [pscustomobject]@{ Account = 'you@lab.example'; TenantId = '00000000-0000-0000-0000-000000000000'; Scopes = @('User.Read'); AuthType = 'Delegated' } }
function global:Get-MgApplication { Sim "Get-MgApplication $($args -join ' ')"; $null }
function global:Get-MgServicePrincipal {
    Sim 'Get-MgServicePrincipal (Microsoft Graph)'
    $n = 0
    $scopes = 'User.Read', 'User.Read.All', 'AuditLog.Read.All', 'DeviceManagementManagedDevices.Read.All', 'eDiscovery.ReadWrite.All',
        'AuditLogsQuery-Exchange.Read.All', 'MailboxSettings.Read', 'Sites.Selected', 'Mail.Send', 'DeviceManagementManagedDevices.PrivilegedOperations.All' |
        ForEach-Object { $n++; [pscustomobject]@{ Value = $_; Id = ('00000000-0000-0000-0001-{0:d12}' -f $n) } }
    $roles = 'User.Read.All', 'DeviceManagementManagedDevices.Read.All', 'Sites.Selected', 'Mail.Send', 'Directory.Read.All' |
        ForEach-Object { $n++; [pscustomobject]@{ Value = $_; Id = ('00000000-0000-0000-0002-{0:d12}' -f $n) } }
    [pscustomobject]@{ AppId = '00000003-0000-0000-c000-000000000000'; Id = 'graph-sp'; AppRoles = @($roles); Oauth2PermissionScopes = @($scopes) }
}

# ---------------------------------------------------------------- the tour
if ($Kit -in 'All', 'HealthReportKit') {
    Show-Kit 'HealthReportKit' 'Labs 5-6'
    Import-Module (Join-Path $examples 'HealthReportKit/ADHealthReport/ADHealthReport.psd1') -Force
    $cfg = Join-Path $work 'HealthReport.psd1'
    Set-Content -Path $cfg -Value "@{ DomainControllers = @('dc01','dc02'); Services = @('NTDS','DNS','DFSR','Netlogon','W32Time'); Report = @{ Title = 'Weekly AD Health'; OutputPath = '$work/reports' }; Mail = @{ Enabled = `$true; From = 'reports@lab.example'; To = @('helpdesk@lab.example') } }"
    Show-Step 'Invoke-ADHealthReport -WhatIf: checks two DCs, would write the report and send mail'
    Invoke-ADHealthReport -ConfigPath $cfg -WhatIf | Format-Table ComputerName, Reachable, Healthy, DFSR, Error -AutoSize | Out-String -Width 160 | Write-Host
    Write-Host "  Report folder created? $(Test-Path "$work/reports")"
}

if ($Kit -in 'All', 'RunbookKit') {
    Show-Kit 'RunbookKit' 'Lab 8'
    Import-Module (Join-Path $examples 'RunbookKit/RunbookKit/RunbookKit.psd1') -Force
    $runbook = Join-Path $examples 'RunbookKit/runbooks/Disable-StaleComputers.psd1'
    $plans = Join-Path $work 'plans'
    Show-Step 'New-RunbookPlan -WhatIf: what would be planned (no plan file)'
    $p = New-RunbookPlan -RunbookPath $runbook -OutputPath $plans -WhatIf
    Write-Host "  Targets: $(@($p.Targets).Name -join ', ')   Plan folder created? $(Test-Path $plans)"
    Show-Step 'Make the plan for real (read-only against AD), then try to approve it yourself'
    $file = New-RunbookPlan -RunbookPath $runbook -OutputPath $plans -InformationAction SilentlyContinue
    Try-Step { Approve-RunbookPlan -PlanPath $file.FullName -Confirm:$false | Out-Null }
    Show-Step 'Invoke-RunbookPlan before anyone approved it'
    Try-Step { Invoke-RunbookPlan -PlanPath $file.FullName -LogPath (Join-Path $work 'runbook.log') -WhatIf | Out-Null }
    Show-Step 'A second person approves, then Invoke-RunbookPlan -WhatIf'
    $rbk = Get-Module RunbookKit
    & $rbk { function script:Get-CurrentOperator { 'LAB\second-person' } }
    Approve-RunbookPlan -PlanPath $file.FullName -Confirm:$false | Out-Null
    Invoke-RunbookPlan -PlanPath $file.FullName -LogPath (Join-Path $work 'runbook.log') -WhatIf | Out-Null
}

if ($Kit -in 'All', 'ConnectKit') {
    Show-Kit 'ConnectKit' 'Lab 9'
    Import-Module (Join-Path $examples 'ConnectKit/ConnectKit/ConnectKit.psd1') -Force
    $base = 'https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/resourceGroups'
    Show-Step 'Invoke-LabApi DELETE on a VM inside the lab resource group, -WhatIf'
    Invoke-LabApi -Uri "$base/rg-seminar-lab/providers/Microsoft.Compute/virtualMachines/lab-srv01?api-version=2024-07-01" -Method DELETE -LogPath "$work/logs" -WhatIf
    Show-Step 'Invoke-LabApi DELETE on a resource group outside the lab'
    Try-Step { Invoke-LabApi -Uri "$base/rg-payroll?api-version=2021-04-01" -Method DELETE -LogPath "$work/logs" -Confirm:$false }
    Show-Step 'Invoke-LabApi PUT at subscription level (a role assignment)'
    Try-Step { Invoke-LabApi -Uri 'https://management.azure.com/subscriptions/00000000-0000-0000-0000-000000000001/providers/Microsoft.Authorization/roleAssignments/x?api-version=2022-04-01' -Method PUT -LogPath "$work/logs" -Confirm:$false }
    Show-Step 'New-McpConfig -WhatIf: the .mcp.json it would write'
    New-McpConfig -Path (Join-Path $work '.mcp.json') -IncludeAzure -WhatIf | Out-Null
}

if ($Kit -in 'All', 'IntuneDeviceKit') {
    Show-Kit 'IntuneDeviceKit' 'Lab 10'
    Import-Module (Join-Path $examples 'IntuneDeviceKit/IntuneDeviceKit/IntuneDeviceKit.psd1') -Force
    $dev = [pscustomobject]@{ Id = '11111111-2222-3333-4444-555555555555'; DeviceName = 'LAPTOP-0042' }
    Show-Step 'Sync, then Wipe, with -WhatIf'
    $dev | Invoke-ManagedDeviceAction -Action Sync -WhatIf
    $dev | Invoke-ManagedDeviceAction -Action Wipe -ConfirmDeviceName 'LAPTOP-0042' -WhatIf
    Show-Step 'Wipe with the device name typed wrong'
    Try-Step { $dev | Invoke-ManagedDeviceAction -Action Wipe -ConfirmDeviceName 'laptop-0042' -Confirm:$false }
    Show-Step 'Export-ManagedDeviceReport -WhatIf'
    $dev | Export-ManagedDeviceReport -Path (Join-Path $work 'stale.csv') -WhatIf
}

if ($Kit -in 'All', 'AzLabKit') {
    Show-Kit 'AzLabKit' 'Lab 11'
    Import-Module (Join-Path $examples 'AzLabKit/AzLabKit/AzLabKit.psd1') -Force
    $cfg = Join-Path $examples 'AzLabKit/config/AzLab.psd1'
    $pw = ConvertTo-SecureString 'NotUsed-WhatIf-1!' -AsPlainText -Force
    $azm = Get-Module AzLabKit
    & $azm { function script:Get-MyPublicIp { '203.0.113.10' } }
    Show-Step 'New-AzLab -WhatIf: the whole build, inside its own resource group and VNet'
    New-AzLab -ConfigPath $cfg -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -WhatIf | Out-Null
    Show-Step 'New-AzLab with az signed in to a production subscription'
    $global:SimSubscription = 'Contoso-Production'
    Try-Step { New-AzLab -ConfigPath $cfg -AdminPassword $pw -TypedSubscriptionName 'Contoso-Production' -WhatIf | Out-Null }
    $global:SimSubscription = 'Training Lab Sub'
    Show-Step 'New-AzLab when rg-seminar-lab already exists but someone else made it'
    $global:SimRgExists = $true; $global:SimRgTags = @{ app = 'payroll' }
    Try-Step { New-AzLab -ConfigPath $cfg -AdminPassword $pw -TypedSubscriptionName 'Training Lab Sub' -WhatIf | Out-Null }
    Show-Step 'Remove-AzLab on that same group (not ours)'
    Try-Step { Remove-AzLab -ConfigPath $cfg -TypedResourceGroup 'rg-seminar-lab' -WhatIf }
    Show-Step 'Remove-AzLab -WhatIf on the real lab group (tagged by the kit)'
    $global:SimRgTags = @{ createdBy = 'AzLabKit'; purpose = 'training' }
    Remove-AzLab -ConfigPath $cfg -TypedResourceGroup 'rg-seminar-lab' -WhatIf
    $global:SimRgExists = $false; $global:SimRgTags = $null
}

if ($Kit -in 'All', 'AppRegKit') {
    Show-Kit 'AppRegKit' 'stretch'
    Import-Module (Join-Path $examples 'AppRegKit/AppRegKit/AppRegKit.psd1') -Force
    $apps = Import-PowerShellDataFile (Join-Path $examples 'AppRegKit/config/apps.psd1')
    Show-Step 'New-AppRegistrationFromConfig -WhatIf (first app)'
    New-AppRegistrationFromConfig -App $apps.Apps[0] -OutputPath (Join-Path $work 'out') -WhatIf | Out-Null
    Show-Step 'New-AppRegistrationSet -WhatIf: the four seminar apps from Lab 4, with their Azure role'
    New-AppRegistrationSet -ConfigPath (Join-Path $examples 'AppRegKit/config/seminar-apps.psd1') -OutputPath (Join-Path $work 'out') -WhatIf | Out-Null
    Show-Step 'Grant-AppAzureRole outside the lab resource group'
    Try-Step { Grant-AppAzureRole -ClientId '<client ID>' -ResourceGroup 'rg-prod-core' -Role Contributor -WhatIf }
}

if ($Kit -in 'All', 'LegalHoldKit') {
    Show-Kit 'LegalHoldKit' 'Capstone A'
    Import-Module (Join-Path $examples 'LegalHoldKit/LegalHoldKit/LegalHoldKit.psd1') -Force
    $lhCfg = Join-Path $work 'legalhold.psd1'
    (Get-Content (Join-Path $examples 'LegalHoldKit/config/LegalHold.Config.psd1') -Raw) `
        -replace "AuditPollSeconds\s*=\s*\d+", 'AuditPollSeconds = 0' `
        -replace "LogPath\s*=\s*'[^']*'", "LogPath = '$(Join-Path $work 'lh-logs')'" `
        -replace "CasePath\s*=\s*'[^']*'", "CasePath = '$(Join-Path $work 'lh-cases')'" | Set-Content $lhCfg
    # The tour plays the people. If it is run from inside Claude Code, hide the agent markers for the
    # "person" steps (the kit would otherwise refuse every approval, which is exactly what it should do).
    $agentVars = @{ CLAUDECODE = $env:CLAUDECODE; CLAUDE_CODE_ENTRYPOINT = $env:CLAUDE_CODE_ENTRYPOINT }
    $env:CLAUDECODE = $null; $env:CLAUDE_CODE_ENTRYPOINT = $null
    Show-Step 'New-LegalHoldPlan (read-only plan, written to the case folder)'
    $planFile = New-LegalHoldPlan -Mailbox 'pat@contoso.example' -CaseName 'CASE-TOUR' -Reason 'Tour' -ConfigPath $lhCfg
    Show-Step 'Approve-LegalHoldPlan by the person who wrote it'
    Try-Step { Approve-LegalHoldPlan -PlanPath $planFile.FullName -ConfigPath $lhCfg -Confirm:$false }
    Show-Step 'Approve-LegalHoldPlan from inside an AI agent'
    $env:CLAUDECODE = '1'
    Try-Step { Approve-LegalHoldPlan -PlanPath $planFile.FullName -ConfigPath $lhCfg -Confirm:$false }
    $env:CLAUDECODE = $null
    Show-Step 'Invoke-LegalHold on the unapproved plan'
    Try-Step { Invoke-LegalHold -PlanPath $planFile.FullName -ConfigPath $lhCfg -Confirm:$false }
    Show-Step 'A second person approves, then Invoke-LegalHold -WhatIf'
    $savedUser = $env:USERNAME; $env:USERNAME = 'second-approver'
    try {
        $null = Approve-LegalHoldPlan -PlanPath $planFile.FullName -ConfigPath $lhCfg -Confirm:$false
        Invoke-LegalHold -PlanPath $planFile.FullName -ConfigPath $lhCfg -WhatIf | Out-Null
    } finally { $env:USERNAME = $savedUser }
    Show-Step 'Get-MailboxRiskSignal (read-only investigation)'
    $findings = Get-MailboxRiskSignal -Mailbox 'pat@contoso.example' -ConfigPath $lhCfg
    $findings | Select-Object Category, Severity, Detail | Format-Table -AutoSize | Out-String -Width 160 | Write-Host
    Show-Step 'Export-EvidencePack -WhatIf'
    $findings | Export-EvidencePack -CaseName 'CASE-TOUR' -ConfigPath $lhCfg -WhatIf
    foreach ($k in $agentVars.Keys) { Set-Item -Path "env:$k" -Value $agentVars[$k] -ErrorAction SilentlyContinue }
}

if ($Kit -in 'All', 'DemoLabKit') {
    Show-Kit 'DemoLabKit' 'stretch'
    Import-Module (Join-Path $examples 'DemoLabKit/DemoLabKit/DemoLabKit.psd1') -Force
    Show-Step 'Restart-LabVM -WhatIf, then a VM outside the lab prefix'
    Restart-LabVM -VMName 'LAB-DC1' -Prefix 'LAB-' -WhatIf
    Try-Step { Restart-LabVM -VMName 'PROD-SQL01' -Prefix 'LAB-' -WhatIf }
}

Write-Host "`nDone. Every 'What if' line is a change that was NOT made. A red WRITE-GOT-THROUGH line would mean a change escaped -WhatIf: there should be none." -ForegroundColor Yellow
Remove-Item -Path $work -Recurse -Force -ErrorAction SilentlyContinue

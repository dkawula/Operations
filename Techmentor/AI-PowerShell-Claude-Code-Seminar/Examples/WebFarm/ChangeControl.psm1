<#
  ChangeControl.psm1 - change requests for the web farm, used by Invoke-WebFarmTracker.ps1, Publish-DaveAISites.ps1
  and the Change Control site (Start-WebFarmConsole.ps1).

  Lifecycle (field names follow ServiceNow change_request so a later integration is a field mapping):
      New -> Authorize (approval requested) -> Scheduled (approved) -> Implement -> Review -> Closed
                         \-> Canceled (rejected)          \-> Canceled (withdrawn)
  Rules enforced here, not only in the UI:
    - approvers must be in Config\settings.json ChangeControl.ApproverGroups (checked by the caller with the
      approver's Windows identity) and, by default, cannot approve their own change (separation of duties)
    - ApprovalsRequired approvals move the change to Scheduled
    - work runs only while approved and inside the planned window (Emergency changes may start early)
    - every action is appended to the change's activity log with who and when
  Storage: Data\changecontrol\CHGnnnnnnn.json (one file per change), serialized by a named mutex.
#>
$script:Root = $PSScriptRoot
$script:Dir = Join-Path $PSScriptRoot 'Data\changecontrol'
$script:CfgPath = Join-Path $PSScriptRoot 'Config\settings.json'
$script:Utf8 = [Text.UTF8Encoding]::new($false)

function Get-CcNow { (Get-Date).ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ssZ') }
function ConvertTo-CcUtc($v) { if (-not $v) { return $null }; ([datetimeoffset]::Parse("$v")).UtcDateTime }

function Get-CcConfig {
  $d = [ordered]@{
    Enforce = $true                         # -Fix and -BeginRelease refuse to run without an approved change
    ApproverGroups = @('CLAUDE\GG-WebFarm-CAB')
    RequireDifferentApprover = $true        # separation of duties
    ApprovalsRequired = 1
    DefaultWindowMinutes = 120
    AssignmentGroup = 'Web Platform'
    ServiceNow = [ordered]@{ Enabled = $false; Instance = ''; Table = 'change_request'; Note = 'Future: sync change requests to ServiceNow' }
  }
  $all = if (Test-Path $script:CfgPath) { Get-Content $script:CfgPath -Raw | ConvertFrom-Json -AsHashtable } else { @{} }
  if (-not $all.Contains('ChangeControl')) { $all['ChangeControl'] = $d; [IO.File]::WriteAllText($script:CfgPath, (ConvertTo-Json $all -Depth 10), $script:Utf8) }
  $c = $all['ChangeControl']; foreach ($k in $d.Keys) { if (-not $c.Contains($k)) { $c[$k] = $d[$k] } }
  $c
}

function Use-CcLock([scriptblock]$Body) {
  if (-not (Test-Path $script:Dir)) { New-Item -ItemType Directory $script:Dir -Force | Out-Null }
  $m = [Threading.Mutex]::new($false, 'Global\WebFarmChangeControl')
  try { try { [void]$m.WaitOne([TimeSpan]::FromSeconds(30)) } catch [Threading.AbandonedMutexException] {}; & $Body }
  finally { try { $m.ReleaseMutex() } catch {}; $m.Dispose() }
}
function Read-CcFile($n) { $p = Join-Path $script:Dir "$n.json"; if (-not (Test-Path $p)) { throw "Change $n does not exist." }; Get-Content $p -Raw | ConvertFrom-Json -AsHashtable -DateKind String }
function Save-CcFile($c) { $c.sys_updated_on = Get-CcNow; [IO.File]::WriteAllText((Join-Path $script:Dir "$($c.number).json"), (ConvertTo-Json $c -Depth 12), $script:Utf8) }
function Add-CcActivity($c, $who, $action, $text) { $c.activity = @($c.activity) + [ordered]@{ t = (Get-CcNow); by = $who; action = $action; text = $text } }

function Get-CcChange([string]$Number) {
  if (-not (Test-Path $script:Dir)) { return @() }
  if ($Number) { return Read-CcFile $Number }
  @(Get-ChildItem $script:Dir -Filter 'CHG*.json' | Sort-Object Name -Descending | ForEach-Object { Get-Content $_.FullName -Raw | ConvertFrom-Json -AsHashtable -DateKind String })
}

function New-CcChange {
  param([Parameter(Mandatory)][string]$ShortDescription, [string]$Description = '', [ValidateSet('Normal', 'Emergency')][string]$Type = 'Normal',
    [ValidateSet('High', 'Moderate', 'Low')][string]$Risk = 'Moderate', [ValidateSet('High', 'Medium', 'Low')][string]$Impact = 'Medium',
    [string]$Category = 'Web farm', [ValidateSet('HealthCheck', 'Release', 'Manual', 'Retrospective')][string]$Source = 'Manual',
    [object[]]$Items = @(), [string[]]$LinkedDetections = @(), $StartDate, $EndDate,
    [string]$ImplementationPlan = '', [string]$BackoutPlan = '', [string]$TestPlan = '', [string]$Justification = '', [string]$ConfigurationItem = '',
    [Parameter(Mandatory)][string]$RequestedBy)
  $cfg = Get-CcConfig
  $s = if ($StartDate) { ConvertTo-CcUtc $StartDate } else { (Get-Date).ToUniversalTime() }
  $e = if ($EndDate) { ConvertTo-CcUtc $EndDate } else { $s.AddMinutes([int]$cfg.DefaultWindowMinutes) }
  if ($e -le $s) { throw 'The planned end must be after the planned start.' }
  if ($Source -ne 'Retrospective' -and -not $BackoutPlan.Trim()) { throw 'A backout plan is required.' }
  Use-CcLock {
    $max = @(Get-ChildItem $script:Dir -Filter 'CHG*.json' | ForEach-Object { [int]($_.BaseName.Substring(3)) } | Measure-Object -Maximum).Maximum
    $num = 'CHG{0:D7}' -f ([Math]::Max(10000, [int]$max) + 1)
    $retro = $Source -eq 'Retrospective'
    $c = [ordered]@{
      number = $num; short_description = $ShortDescription; description = $Description; justification = $Justification
      type = $Type; category = $Category; risk = $Risk; impact = $Impact; u_source = $Source; cmdb_ci = $ConfigurationItem
      assignment_group = $cfg.AssignmentGroup; requested_by = $RequestedBy; assigned_to = $RequestedBy
      start_date = $s.ToString('yyyy-MM-ddTHH:mm:ssZ'); end_date = $e.ToString('yyyy-MM-ddTHH:mm:ssZ')
      implementation_plan = $ImplementationPlan; backout_plan = $BackoutPlan; test_plan = $TestPlan
      state = 'Authorize'; approval = 'requested'; approvals = @(); approvals_required = [int]$cfg.ApprovalsRequired
      u_items = @($Items); u_linked_detections = @($LinkedDetections); u_results = @(); u_release = $null
      work_start = $null; work_end = $null; close_code = $null; close_notes = $null
      sys_created_on = (Get-CcNow); sys_created_by = $RequestedBy; sys_updated_on = $null; activity = @()
      u_servicenow_sys_id = $null
    }
    Add-CcActivity $c $RequestedBy 'Created' ("$Type change raised from $Source" + $(if ($retro) { ' (retrospective: records a change that was already made without approval)' } else { '' }))
    Add-CcActivity $c 'system' 'Approval requested' "Waiting for $($c.approvals_required) approval(s) from $($cfg.ApproverGroups -join ', ')"
    Save-CcFile $c
    $c
  }
}

function Approve-CcChange {
  param([Parameter(Mandatory)][string]$Number, [Parameter(Mandatory)][string]$Approver, [Parameter(Mandatory)][bool]$ApproverIsInGroup, [string]$Comment = '', [switch]$Reject)
  $cfg = Get-CcConfig
  Use-CcLock {
    $c = Read-CcFile $Number
    if ($c.state -ne 'Authorize') { throw "$Number is in state '$($c.state)'; only changes waiting for approval can be approved or rejected." }
    if (-not $ApproverIsInGroup) { throw "$Approver is not a change approver (members of $($cfg.ApproverGroups -join ', '))." }
    if ($cfg.RequireDifferentApprover -and $Approver -eq $c.requested_by) { throw "Separation of duties: $Approver requested $Number and cannot approve it." }
    if (@($c.approvals | Where-Object { $_.approver -eq $Approver }).Count) { throw "$Approver has already recorded a decision on $Number." }
    if ($Reject -and -not $Comment.Trim()) { throw 'A reason is required to reject a change.' }
    $c.approvals = @($c.approvals) + [ordered]@{ approver = $Approver; state = $(if ($Reject) { 'rejected' } else { 'approved' }); comments = $Comment; sys_created_on = (Get-CcNow) }
    if ($Reject) {
      $c.approval = 'rejected'; $c.state = 'Canceled'; $c.close_code = 'Rejected'; $c.close_notes = $Comment
      Add-CcActivity $c $Approver 'Rejected' $Comment
    } else {
      Add-CcActivity $c $Approver 'Approved' $Comment
      if (@($c.approvals | Where-Object state -eq 'approved').Count -ge [int]$c.approvals_required) {
        $c.approval = 'approved'; $c.state = 'Scheduled'
        Add-CcActivity $c 'system' 'Scheduled' "Approved. Work may run between $($c.start_date) and $($c.end_date) UTC."
      }
    }
    Save-CcFile $c; $c
  }
}

function Test-CcCanImplement([string]$Number) {
  $c = Read-CcFile $Number; $now = (Get-Date).ToUniversalTime()
  if ($c.approval -ne 'approved') { return [pscustomobject]@{ Ok = $false; Reason = "$Number is not approved (approval: $($c.approval))."; Change = $c } }
  if ($c.state -notin 'Scheduled', 'Implement') { return [pscustomobject]@{ Ok = $false; Reason = "$Number is in state '$($c.state)'."; Change = $c } }
  $s = ConvertTo-CcUtc $c.start_date; $e = ConvertTo-CcUtc $c.end_date
  if ($now -gt $e) { return [pscustomobject]@{ Ok = $false; Reason = "The change window for $Number ended at $($c.end_date) UTC. Raise a new change or extend it with approval."; Change = $c } }
  if ($now -lt $s -and $c.type -ne 'Emergency') { return [pscustomobject]@{ Ok = $false; Reason = "The change window for $Number starts at $($c.start_date) UTC."; Change = $c } }
  [pscustomobject]@{ Ok = $true; Reason = 'Approved and inside the change window.'; Change = $c }
}

function Set-CcState {
  param([Parameter(Mandatory)][string]$Number, [Parameter(Mandatory)][ValidateSet('Implement', 'Review', 'Closed', 'Canceled')][string]$State,
    [Parameter(Mandatory)][string]$By, [string]$Note = '', [string]$CloseCode, [object[]]$Results, [string]$Release)
  Use-CcLock {
    $c = Read-CcFile $Number
    $ok = @{ Implement = @('Scheduled', 'Implement'); Review = @('Implement'); Closed = @('Review'); Canceled = @('New', 'Authorize', 'Scheduled') }[$State]
    if ($c.state -notin $ok) { throw "$Number cannot move from '$($c.state)' to '$State'." }
    if ($State -eq 'Closed' -and -not $CloseCode) { throw 'A close code is required.' }
    if ($State -eq 'Canceled' -and $By -ne $c.requested_by -and -not $Note) { throw 'A reason is required to cancel a change you did not raise.' }
    switch ($State) {
      'Implement' { if (-not $c.work_start) { $c.work_start = Get-CcNow } }
      'Review' { $c.work_end = Get-CcNow }
      'Closed' { $c.close_code = $CloseCode; $c.close_notes = $Note }
      'Canceled' { $c.close_code = 'Canceled'; $c.close_notes = $Note }
    }
    if ($Results) { $c.u_results = @($c.u_results) + @($Results) }
    if ($Release) { $c.u_release = $Release }
    $c.state = $State
    Add-CcActivity $c $By $State $Note
    Save-CcFile $c; $c
  }
}

function Add-CcNote([string]$Number, [string]$By, [string]$Text) {
  if (-not $Text.Trim()) { throw 'The note is empty.' }
  Use-CcLock { $c = Read-CcFile $Number; Add-CcActivity $c $By 'Work note' $Text; Save-CcFile $c; $c }
}

# Shape a change the way the ServiceNow Table API (POST /api/now/table/change_request) expects it. Not called yet.
function ConvertTo-CcServiceNow($c) {
  $stateMap = @{ New = -5; Assess = -4; Authorize = -3; Scheduled = -2; Implement = -1; Review = 0; Closed = 3; Canceled = 4 }
  $closeMap = @{ 'Successful' = 'successful'; 'Successful with issues' = 'successful_issues'; 'Unsuccessful' = 'unsuccessful' }
  [ordered]@{
    short_description = $c.short_description; description = (@($c.description, $c.justification) | Where-Object { $_ }) -join "`n`n"
    type = $c.type.ToLower(); category = $c.category; risk = $c.risk.ToLower(); impact = @{ High = 1; Medium = 2; Low = 3 }[$c.impact]
    state = $stateMap[$c.state]; approval = $c.approval; assignment_group = $c.assignment_group; requested_by = $c.requested_by
    start_date = $c.start_date; end_date = $c.end_date; work_start = $c.work_start; work_end = $c.work_end
    implementation_plan = $c.implementation_plan; backout_plan = $c.backout_plan; test_plan = $c.test_plan
    close_code = $closeMap[$c.close_code]; close_notes = $c.close_notes; correlation_id = $c.number; correlation_display = 'WebFarmChangeControl'
  }
}

Export-ModuleMember -Function Get-CcConfig, Get-CcChange, New-CcChange, Approve-CcChange, Test-CcCanImplement, Set-CcState, Add-CcNote, ConvertTo-CcServiceNow

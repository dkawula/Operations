function Invoke-RunbookPlan {
    <#
    .SYNOPSIS
        Step 3 of 3. Applies an approved, unexpired, unchanged plan, one target at a time, with a log.
    .DESCRIPTION
        Guardrails, in order: approval present; hash unchanged since approval; approval not expired;
        -WhatIf honoured per target; stop after MaxFailures; JSON-lines log of every step for audit and undo.
    .EXAMPLE
        Invoke-RunbookPlan -PlanPath .\plans\plan-<id>.json -LogPath .\logs -WhatIf
    #>
    [CmdletBinding(SupportsShouldProcess)]
    param(
        [Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$PlanPath,
        [Parameter(Mandatory)] [string]$LogPath,
        [int]$MaxFailures = 1,
        [datetime]$Now = (Get-Date)
    )
    $plan = Get-RunbookPlan -PlanPath $PlanPath

    if (-not $plan.ApprovedBy) { throw 'Plan is not approved. Run Approve-RunbookPlan first (a different person if two-person is on).' }
    $hash = Get-PlanHash -Plan $plan
    if ($hash -ne $plan.ApprovedHash) { throw 'Plan changed after approval. Make and approve a new plan.' }
    $approvedAt = ConvertFrom-RunbookTimestamp -Value $plan.ApprovedAt
    if ($Now.ToUniversalTime() -gt $approvedAt.ToUniversalTime().AddHours([int]$plan.ApprovalExpiresHours)) {
        throw "Approval expired ($($plan.ApprovalExpiresHours)h). Make a new plan: the world may have changed."
    }

    $handler = Get-RunbookHandler -Name $plan.Handler
    $runId = '{0:yyyyMMdd-HHmmss}-{1}' -f $Now, $plan.PlanId.Substring(0, 8)
    $null = New-Item -Path $LogPath -ItemType Directory -Force -WhatIf:$false   # the log folder is created even on a dry run
    $log = Join-Path $LogPath "run-$runId.jsonl"
    Write-RunbookLog -Path $log -Entry @{ Event = 'Start'; RunId = $runId; PlanId = $plan.PlanId; Runbook = $plan.Runbook; Operator = (Get-CurrentOperator); ApprovedBy = $plan.ApprovedBy; WhatIf = [bool]$WhatIfPreference }

    $failures = 0
    foreach ($t in $plan.Targets) {
        if (-not $PSCmdlet.ShouldProcess($t.Name, $plan.Runbook)) {
            Write-RunbookLog -Path $log -Entry @{ Event = 'Skipped'; Target = $t.Id; Reason = 'WhatIf' }
            continue
        }
        try {
            & $handler.Apply -Target $t -RunId $runId
            Write-RunbookLog -Path $log -Entry @{ Event = 'Applied'; Target = $t.Id; Name = $t.Name }
        }
        catch {
            $failures++
            Write-RunbookLog -Path $log -Entry @{ Event = 'Failed'; Target = $t.Id; Error = $_.Exception.Message }
            if ($failures -ge $MaxFailures) {
                Write-RunbookLog -Path $log -Entry @{ Event = 'Stopped'; Reason = "Reached $MaxFailures failure(s)" }
                throw "Stopped after $failures failure(s). Log: $log. Undo what was applied with Undo-RunbookRun."
            }
        }
    }
    Write-RunbookLog -Path $log -Entry @{ Event = 'End'; Failures = $failures }
    Get-Item $log
}

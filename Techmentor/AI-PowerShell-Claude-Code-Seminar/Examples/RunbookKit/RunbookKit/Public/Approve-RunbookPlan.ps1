function Approve-RunbookPlan {
    <#
    .SYNOPSIS
        Step 2 of 3. A human approves a reviewed plan. Records who, when, and the exact plan hash.
    .DESCRIPTION
        Refuses when the plan was edited after it was made, or (two-person rule) when the approver made the plan.
        Keep this command out of reach of an AI agent: see .claude/settings.json in this kit.
    .EXAMPLE
        Approve-RunbookPlan -PlanPath .\plans\plan-<id>.json
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)] [ValidateScript({ Test-Path $_ -PathType Leaf })] [string]$PlanPath)

    $plan = Get-RunbookPlan -PlanPath $PlanPath
    if ((Get-PlanHash -Plan $plan) -ne $plan.Hash) { throw 'Plan file was changed after it was created. Make a new plan.' }

    $me = Get-CurrentOperator
    if ($plan.RequireTwoPerson -and $me -eq $plan.CreatedBy) {
        throw "Two-person rule: $me made this plan, so someone else must approve it."
    }
    if ($PSCmdlet.ShouldProcess("$($plan.Runbook): $(@($plan.Targets).Count) target(s)", 'Approve plan')) {
        $plan.ApprovedBy = $me
        $plan.ApprovedAt = Get-RunbookTimestamp
        $plan.ApprovedHash = $plan.Hash
        $plan | ConvertTo-Json -Depth 6 | Set-Content -Path $PlanPath -Encoding UTF8
    }
    $plan
}

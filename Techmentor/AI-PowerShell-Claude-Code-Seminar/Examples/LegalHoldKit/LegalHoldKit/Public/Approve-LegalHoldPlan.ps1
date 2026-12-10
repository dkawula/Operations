function Approve-LegalHoldPlan {
    <#
    .SYNOPSIS
    The second person signs off on a plan by its hash. The approver can't be the planner, and an AI agent can never approve.
    #>
    [CmdletBinding(SupportsShouldProcess, ConfirmImpact = 'High')]
    param([Parameter(Mandatory)][string]$PlanPath, [Parameter(Mandatory)][string]$ConfigPath)
    $cfg = Import-LegalHoldConfig -Path $ConfigPath
    if (Test-LHRunByAgent) { throw 'REFUSED: approval must be typed by a person, never by an AI agent. Run this in your own terminal.' }
    $plan = Get-Content -LiteralPath $PlanPath -Raw | ConvertFrom-Json
    if ((Get-LHPlanHash -Plan $plan) -ne $plan.Hash) { throw 'REFUSED: the plan was changed after it was written. Make a new plan.' }
    $me = Get-LHOperator
    if ($me -eq $plan.CreatedBy) { throw "REFUSED: $me wrote this plan. A different person must approve it (two-person rule)." }
    if ($plan.ApprovedBy) { throw "Already approved by $($plan.ApprovedBy)." }

    if ($PSCmdlet.ShouldProcess("$($plan.CaseName): $($plan.Mailbox) [$($plan.Method)]", "Approve plan $($plan.Hash.Substring(0,12))")) {
        $plan.ApprovedBy = $me
        $plan.ApprovedAt = [DateTime]::UtcNow.ToString('yyyy-MM-dd HH:mm:ss', [Globalization.CultureInfo]::InvariantCulture) + 'Z'
        $plan | ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $PlanPath -Encoding UTF8
        Write-LegalHoldLog -LogPath $cfg.LogPath -Entry @{ action = 'approve'; case = $plan.CaseName; hash = $plan.Hash; approvedBy = $me; createdBy = $plan.CreatedBy }
    }
    $plan
}
